import Foundation
import CryptoKit

enum CatalogError: LocalizedError {
    case invalid, limit, missingHash, mismatch
    var errorDescription: String? {
        switch self {
        case .invalid: return "Indice non valido. Scegli un file Packages di testo non compresso, in UTF-8."
        case .limit: return "Limite superato. Usa un indice fino a 16 MiB e 20.000 voci o un DEB fino a 4 GiB."
        case .missingHash: return "Impronta SHA-256 non disponibile."
        case .mismatch: return "Il file non corrisponde alla voce selezionata. Controlla versione e architettura."
        }
    }
}

struct CatalogItem: Identifiable, Hashable, Sendable {
    let package, version, architecture, name, summary, depends, category: String
    let sha256: String?
    let size: Int64?
    var id: String { [package, version, architecture].joined(separator: "\n") }

    init(_ fields: [String: String]) throws {
        guard let key = fields["package"], let release = fields["version"],
              let arch = fields["architecture"],
              [key, release, arch].allSatisfy({ !$0.isEmpty && $0.utf8.count <= 256 && !$0.contains(where: \.isWhitespace) })
        else { throw CatalogError.invalid }
        package = key
        version = release
        architecture = arch
        name = fields["name"] ?? key
        summary = fields["description"] ?? ""
        depends = fields["depends"] ?? ""
        category = fields["section"] ?? "Altro"
        if let hash = fields["sha256"] {
            guard hash.utf8.count == 64, hash.allSatisfy(\.isHexDigit) else { throw CatalogError.invalid }
            sha256 = hash.lowercased()
        } else { sha256 = nil }
        if let value = fields["size"] {
            guard let count = Int64(value), count >= 0 else { throw CatalogError.invalid }
            size = count
        } else { size = nil }
    }
}

actor Catalog {
    let location: URL
    init(location: URL) { self.location = location }

    static func parse(_ data: Data) throws -> [CatalogItem] {
        guard data.count <= 16_777_216 else { throw CatalogError.limit }
        guard let text = String(data: data, encoding: .utf8), !text.utf8.contains(0) else { throw CatalogError.invalid }
        var entries = [CatalogItem]()
        var ids = Set<String>()
        var fields = [String: String]()
        var last = ""
        func finish() throws {
            guard !fields.isEmpty else { return }
            guard entries.count < 20_000 else { throw CatalogError.limit }
            let item = try CatalogItem(fields)
            guard ids.insert(item.id).inserted else { throw CatalogError.invalid }
            entries.append(item)
            fields.removeAll()
            last = ""
        }
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        var start = normalized.startIndex
        while start < normalized.endIndex {
            try Task.checkCancellation()
            let end = normalized[start...].firstIndex(of: "\n") ?? normalized.endIndex
            let line = normalized[start..<end]
            start = end == normalized.endIndex ? end : normalized.index(after: end)
            guard line.utf8.count <= 65_536 else { throw CatalogError.limit }
            if line.isEmpty { try finish(); continue }
            if line.first == " " || line.first == "\t" {
                guard !last.isEmpty else { throw CatalogError.invalid }
                if last == "description" || last == "depends" {
                    let part = line.dropFirst()
                    guard fields[last, default: ""].utf8.count + part.utf8.count < 65_536 else { throw CatalogError.limit }
                    fields[last, default: ""] += (last == "description" ? "\n" : " ") + String(part)
                } else if ["package","version","architecture","sha256","size"].contains(last) {
                    throw CatalogError.invalid
                }
                continue
            }
            guard let colon = line.firstIndex(of: ":"), colon != line.startIndex else { throw CatalogError.invalid }
            last = line[..<colon].lowercased()
            guard fields.count < 256, fields[last] == nil else { throw CatalogError.invalid }
            fields[last] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        try finish()
        guard !entries.isEmpty else { throw CatalogError.invalid }
        return entries
    }

    func read(_ source: URL? = nil) throws -> [CatalogItem] {
        let url = source ?? location
        if source == nil && !FileManager.default.fileExists(atPath: url.path) { return [] }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let input = try FileHandle(forReadingFrom: url)
        defer { try? input.close() }
        var data = Data()
        while let block = try input.read(upToCount: 262_144), !block.isEmpty {
            try Task.checkCancellation()
            guard data.count + block.count <= 16_777_216 else { throw CatalogError.limit }
            data.append(block)
        }
        let items = try Self.parse(data)
        if source != nil {
            try Task.checkCancellation()
            try FileManager.default.createDirectory(at: location.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: location, options: .atomic)
        }
        return items
    }

    func verify(_ url: URL, item: CatalogItem) throws {
        guard let expected = item.sha256 else { throw CatalogError.missingHash }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        var hash = SHA256()
        var bytes: Int64 = 0
        while let block = try file.read(upToCount: 1_048_576), !block.isEmpty {
            try Task.checkCancellation()
            bytes += Int64(block.count)
            guard bytes <= 4_294_967_296 else { throw CatalogError.limit }
            if let size = item.size, bytes > size { throw CatalogError.mismatch }
            hash.update(data: block)
        }
        guard (item.size == nil || item.size == bytes),
              hash.finalize().map({ String(format: "%02x", $0) }).joined() == expected
        else { throw CatalogError.mismatch }
    }
}
