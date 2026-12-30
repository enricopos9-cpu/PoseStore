import Foundation
import CryptoKit

enum FeedError: LocalizedError {
    case invalid, mismatch, limit, network
    var errorDescription: String? {
        switch self {
        case .invalid: return "Usa un indirizzo HTTPS e un indice JSON con app e versioni valide."
        case .mismatch: return "La IPA non corrisponde a ID, versione o impronta della sorgente."
        case .limit: return "Superato il limite di 5 MiB per indice o 4 GiB per IPA."
        case .network: return "Sorgente non raggiungibile o risposta non valida. Riprova."
        }
    }
}

struct Release: Codable, Hashable, Sendable {
    let version: String
    let downloadURL: URL
    let minOSVersion, maxOSVersion, localizedDescription, sha256: String?

    func supports(_ os: String) -> Bool {
        if let minOSVersion, os.compare(minOSVersion, options: .numeric) == .orderedAscending { return false }
        if let maxOSVersion, os.compare(maxOSVersion, options: .numeric) == .orderedDescending { return false }
        return true
    }

    func check(_ info: PackageInfo, bundle: String, digest: String) throws {
        guard info.bundle == bundle, info.version == version,
              sha256 == nil || sha256?.lowercased() == digest else { throw FeedError.mismatch }
    }
}

struct Listing: Codable, Hashable, Identifiable, Sendable {
    let name, bundleIdentifier: String
    let developerName, localizedDescription: String?
    let versions: [Release]
    var id: String { bundleIdentifier }

    func update(local: [String: String], os: String) -> String? {
        guard let current = local[id], let latest = versions.first(where: { $0.supports(os) }),
              latest.version.compare(current, options: .numeric) == .orderedDescending else { return nil }
        return latest.version
    }
}

struct Feed: Codable, Identifiable, Sendable {
    let url: URL
    let name: String
    let apps: [Listing]
    let refreshed: Date
    var id: URL { url }

    static func allowed(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "https" && url.host?.isEmpty == false &&
        url.user == nil && url.password == nil
    }

    static func parse(_ data: Data, url: URL) throws -> Feed {
        guard data.count <= 5_242_880 else { throw FeedError.limit }
        guard allowed(url), let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let name = json["name"] as? String, !name.isEmpty,
              let rows = json["apps"] as? [[String: Any]], rows.count <= 5000 else { throw FeedError.invalid }
        var apps = [Listing]()
        var seen = Set<String>()
        for var row in rows {
            try Task.checkCancellation()
            if row["versions"] == nil { row["versions"] = [row] }
            let raw = try JSONSerialization.data(withJSONObject: row)
            guard let app = try? JSONDecoder().decode(Listing.self, from: raw),
                  !app.name.isEmpty, !app.id.isEmpty, !app.versions.isEmpty,
                  app.versions.allSatisfy({ allowed($0.downloadURL) && !$0.version.isEmpty }),
                  seen.insert(app.id).inserted else { continue }
            apps.append(app)
        }
        guard !apps.isEmpty else { throw FeedError.invalid }
        return Feed(url: url, name: name, apps: apps, refreshed: Date())
    }
}

private final class FeedTransfer: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    let limit: Int64
    let report: @Sendable (Int) -> Void
    init(limit: Int64, report: @escaping @Sendable (Int) -> Void) {
        self.limit = limit
        self.report = report
    }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(request.url.map(Feed.allowed) == true ? request : nil)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {}

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
                    totalBytesExpectedToWrite total: Int64) {
        if total > limit || totalBytesWritten > limit { downloadTask.cancel(); return }
        if total > 0 { report(Int(min(100, totalBytesWritten * 100 / total))) }
    }

    func fetch(_ url: URL) async throws -> URL {
        guard Feed.allowed(url) else { throw FeedError.invalid }
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.timeoutIntervalForRequest = 30
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }
        let result: (URL, URLResponse)
        do {
            do { result = try await session.download(from: url, delegate: self) }
            catch let failure as URLError where limit == 5_242_880 &&
                [.networkConnectionLost, .timedOut, .cannotConnectToHost].contains(failure.code) {
                try await Task.sleep(nanoseconds: 1_000_000_000)
                result = try await session.download(from: url, delegate: self)
            }
        }
        catch {
            try Task.checkCancellation()
            if (error as? URLError)?.code == .cancelled { throw FeedError.limit }
            throw error
        }
        let (file, response) = result
        do {
            try Task.checkCancellation()
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  response.url.map(Feed.allowed) == true else { throw FeedError.network }
            guard let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize,
                  size <= limit else { throw FeedError.limit }
            return file
        } catch {
            try? FileManager.default.removeItem(at: file)
            throw error
        }
    }
}

actor FeedStorage {
    private let folder: URL
    init(folder: URL) { self.folder = folder }

    func saved() throws -> [Feed] {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            .compactMap { try? JSONDecoder().decode(Feed.self, from: Data(contentsOf: $0)) }
            .sorted { $0.name < $1.name }
    }

    private func path(_ url: URL) -> URL {
        let digest = SHA256.hash(data: Data(url.absoluteString.utf8)).map { String(format: "%02x", $0) }.joined()
        return folder.appendingPathComponent(digest + ".json")
    }

    func remove(_ url: URL) throws { try FileManager.default.removeItem(at: path(url)) }

    func refresh(_ url: URL) async throws -> Feed {
        let file = try await FeedTransfer(limit: 5_242_880, report: { _ in }).fetch(url)
        defer { try? FileManager.default.removeItem(at: file) }
        let feed = try Feed.parse(Data(contentsOf: file), url: url)
        try Task.checkCancellation()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(feed).write(to: path(url), options: .atomic)
        return feed
    }

    func download(_ release: Release, bundle: String, library: Library,
                  report: @escaping @Sendable (Int) -> Void) async throws {
        let file = try await FeedTransfer(limit: 4_294_967_296, report: report).fetch(release.downloadURL)
        let ipa = file.appendingPathExtension("ipa")
        defer { try? FileManager.default.removeItem(at: file) }
        try FileManager.default.moveItem(at: file, to: ipa)
        defer { try? FileManager.default.removeItem(at: ipa) }
        try await library.add(ipa, expected: (bundle, release))
    }
}
