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

    func items() throws -> [Record] {
        try prepare()
        let folders = try fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
        var records = [Record]()
        for folder in folders {
            let id = folder.lastPathComponent
            if id.hasPrefix(".incoming-") {
                try? fm.removeItem(at: folder)
                continue
            }
            guard id.count == 64, id.allSatisfy(\.isHexDigit),
                  let data = try? Data(contentsOf: folder.appendingPathComponent("info.json")),
                  let info = try? JSONDecoder().decode(PackageInfo.self, from: data),
                  let file = try fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
                    .first(where: { $0.pathExtension.lowercased() == "ipa" }) else { continue }
            let date = try folder.resourceValues(forKeys: [.creationDateKey]).creationDate ?? .distantPast
            records.append(Record(id: id, info: info, date: date, file: file))
        }
        return records.sorted { $0.date > $1.date }
    }

    func add(_ source: URL) throws {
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
        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }
        guard fm.createFile(atPath: copy.path, contents: nil) else { throw InspectionError.invalid }
        let output = try FileHandle(forWritingTo: copy)
        defer { try? output.close() }
        var hash = SHA256()
        var bytes = 0
        while let block = try input.read(upToCount: 1024 * 1024), !block.isEmpty {
            try Task.checkCancellation()
            bytes += block.count
            guard bytes <= 4_294_967_296 else { throw InspectionError.tooLarge }
            hash.update(data: block)
            try output.write(contentsOf: block)
        }
        try output.synchronize()
        let id = hash.finalize().map { String(format: "%02x", $0) }.joined()
        let destination = root.appendingPathComponent(id)
        guard !fm.fileExists(atPath: destination.path) else { throw InspectionError.duplicate }
        let info = try Inspector.inspect(copy)
        try JSONEncoder().encode(info).write(to: stage.appendingPathComponent("info.json"))
        try fm.moveItem(at: stage, to: destination)
    }

    func remove(_ record: Record) throws {
        guard record.id.count == 64, record.id.allSatisfy(\.isHexDigit) else { throw InspectionError.invalid }
        try fm.removeItem(at: root.appendingPathComponent(record.id))
    }
}
