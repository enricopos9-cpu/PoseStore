import Foundation

enum PhoneActions {
    enum Target: String { case install, source }

    private static func link(_ scheme: String, _ action: String, _ fields: [URLQueryItem]) -> URL? {
        var parts = URLComponents()
        parts.scheme = scheme
        parts.host = action
        parts.queryItems = fields
        parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return parts.url
    }

    static func sideStore(_ target: Target, url: URL) -> URL? {
        guard Feed.allowed(url), url.fragment == nil else { return nil }
        return link("sidestore", target.rawValue, [URLQueryItem(name: "url", value: url.absoluteString)])
    }

    static func shortcut(_ value: String) -> URL? {
        let name = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.count <= 120, name.rangeOfCharacter(from: .controlCharacters) == nil else { return nil }
        return link("shortcuts", "run-shortcut", [URLQueryItem(name: "name", value: name)])
    }
}
