import Foundation
import CryptoKit

struct Record: Identifiable, Codable, Hashable, Sendable {
    let id: String
    let info: PackageInfo
    let date: Date
    let file: URL

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

actor Library {
    private let root: URL
    private let fm = FileManager.default

    init(root: URL) { self.root = root }

    private func prepare() throws {
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        var folder = root
        var options = URLResourceValues()
        options.isExcludedFromBackup = true
        try folder.setResourceValues(options)
    }

    struct Scan: Sendable {
        var records = [Record]()
        var problems = [String]()
        var repaired = 0
    }

    func items() throws -> [Record] { try scan().records }

    private func digest(_ url: URL, copyingTo output: FileHandle? = nil,
                        progress: @Sendable (Int) -> Void = { _ in }) throws -> String {
        let input = try FileHandle(forReadingFrom: url)
        defer { try? input.close() }
        var hash = SHA256()
        var bytes = 0
        while let block = try input.read(upToCount: 1024 * 1024), !block.isEmpty {
            try Task.checkCancellation()
            bytes += block.count
            guard bytes <= 4_294_967_296 else { throw InspectionError.tooLarge }
            hash.update(data: block)
            do { try output?.write(contentsOf: block) }
            catch let error as CocoaError where error.code == .fileWriteOutOfSpace { throw InspectionError.space }
            progress(bytes)
        }
        try output?.synchronize()
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    func scan(verify: Bool = false) throws -> Scan {
        try prepare()
        var result = Scan()
        for folder in try fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) {
            try Task.checkCancellation()
            let id = folder.lastPathComponent
            if id.hasPrefix(".incoming-") {
                try? fm.removeItem(at: folder)
                continue
            }
            guard id.count == 64, id.allSatisfy(\.isHexDigit) else { continue }
            var name = String(id.prefix(8))
            do {
                let files = try fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
                    .filter { $0.pathExtension.lowercased() == "ipa" }
                guard files.count == 1, let file = files.first else { throw InspectionError.invalid }
                name = file.lastPathComponent
                let index = folder.appendingPathComponent("info.json")
                let cached = (try? Data(contentsOf: index)).flatMap {
                    try? JSONDecoder().decode(PackageInfo.self, from: $0)
                }
                let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize
                let info: PackageInfo
                if !verify, let cached, let size, cached.bytes == Int64(size) {
                    info = cached
                } else {
                    guard try digest(file) == id else {
                        // Never trust a stale cache on the next launch.
                        try? fm.removeItem(at: index)
                        throw InspectionError.changed
                    }
                    info = try Inspector.inspect(file)
                    if cached != info {
                        try JSONEncoder().encode(info).write(to: index, options: .atomic)
                        result.repaired += 1
                    }
                }
                let date = try folder.resourceValues(forKeys: [.creationDateKey]).creationDate ?? .distantPast
                result.records.append(Record(id: id, info: info, date: date, file: file))
            } catch is CancellationError { throw CancellationError() }
            catch { result.problems.append(name + " · " + error.localizedDescription) }
        }
        result.records.sort { $0.date > $1.date }
        return result
    }

    func add(_ source: URL, expected: (String, Release)? = nil, progress: @Sendable (Int, Int?) -> Void = { _, _ in }) throws {
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }
        guard source.isFileURL, source.pathExtension.lowercased() == "ipa" else {
            throw InspectionError.invalid
        }
        try prepare()
        let stage = root.appendingPathComponent(".incoming-" + UUID().uuidString)
        try fm.createDirectory(at: stage, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: stage) }
        let copy = stage.appendingPathComponent(source.lastPathComponent)
        let size = try source.resourceValues(forKeys: [.fileSizeKey]).fileSize
        if let size {
            guard size <= 4_294_967_296 else { throw InspectionError.tooLarge }
        }
        guard fm.createFile(atPath: copy.path, contents: nil) else { throw InspectionError.write }
        let output = try FileHandle(forWritingTo: copy)
        defer { try? output.close() }
        let id = try digest(source, copyingTo: output) { progress($0, size) }
        try Task.checkCancellation()
        let verified: PackageInfo?
        if let (bundle, release) = expected {
            let metadata = try Inspector.inspect(copy)
            try release.check(metadata, bundle: bundle, digest: id)
            verified = metadata
        } else { verified = nil }
        let destination = root.appendingPathComponent(id)
        if fm.fileExists(atPath: destination.path) {
            let originals = try fm.contentsOfDirectory(at: destination, includingPropertiesForKeys: nil)
                .filter { $0.pathExtension.lowercased() == "ipa" }
            guard originals.count <= 1 else { throw InspectionError.ambiguous }
            if let existing = originals.first, try digest(existing) == id { throw InspectionError.duplicate }
            // Only restore a missing or altered copy from its exact original.
            let restored = try verified ?? Inspector.inspect(copy)
            try Task.checkCancellation()
            if let existing = originals.first {
                _ = try fm.replaceItemAt(existing, withItemAt: copy)
            } else {
                try fm.moveItem(at: copy, to: destination.appendingPathComponent(source.lastPathComponent))
            }
            try JSONEncoder().encode(restored).write(to: destination.appendingPathComponent("info.json"), options: .atomic)
            return
        }
        let info = try verified ?? Inspector.inspect(copy)
        try JSONEncoder().encode(info).write(to: stage.appendingPathComponent("info.json"))
        try Task.checkCancellation()
        try fm.moveItem(at: stage, to: destination)
    }

    // Stage outside Documents so only a complete, verified copy becomes visible.
    func export(_ record: Record, to documents: URL) throws -> URL {
        try prepare()
        try Task.checkCancellation()
        let temporary = root.appendingPathComponent(".incoming-" + UUID().uuidString)
        defer { try? fm.removeItem(at: temporary) }
        guard fm.createFile(atPath: temporary.path, contents: nil) else { throw InspectionError.write }
        let output = try FileHandle(forWritingTo: temporary)
        do {
            let hash = try digest(record.file, copyingTo: output)
            try output.close()
            guard hash == record.id else { throw InspectionError.changed }
        } catch {
            try? output.close()
            throw error
        }
        try Task.checkCancellation()
        try fm.createDirectory(at: documents, withIntermediateDirectories: true)
        let name = "Pose-" + String(record.info.bundle.prefix(70)) + "-" + record.id
        let target = documents.appendingPathComponent(name + ".ipa")
        if fm.fileExists(atPath: target.path) {
            let attributes = try target.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            if attributes.isRegularFile == true, attributes.isSymbolicLink != true,
               try digest(target) == record.id { return target }
            throw TransferError.conflict
        }
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var staged = temporary
        try staged.setResourceValues(values)
        try Task.checkCancellation()
        try fm.moveItem(at: temporary, to: target)
        return target
    }

    func remove(_ record: Record) throws {
        guard record.id.count == 64, record.id.allSatisfy(\.isHexDigit) else { throw InspectionError.invalid }
        try fm.removeItem(at: root.appendingPathComponent(record.id))
    }
}

enum TransferError: LocalizedError {
    case conflict
    var errorDescription: String? {
        "Un altro file ha lo stesso nome. Rinominalo in File → Sul mio iPhone o iPad → PoseStore e riprova."
    }
}
