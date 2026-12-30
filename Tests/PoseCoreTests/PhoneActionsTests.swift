import XCTest
@testable import PoseCore

final class PhoneActionsTests: XCTestCase {
    func testNestedURLs() throws {
        let link = try XCTUnwrap(URL(string: "https://example.org/a%20b.ipa?x=1+2&y=a%26b"))
        for target in [PhoneActions.Target.install, .source] {
            let url = try XCTUnwrap(PhoneActions.sideStore(target, url: link))
            let parts = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))
            XCTAssertEqual(parts.scheme, "sidestore")
            XCTAssertEqual(parts.host, target.rawValue)
            XCTAssertEqual(parts.queryItems, [URLQueryItem(name: "url", value: link.absoluteString)])
            XCTAssertFalse(url.absoluteString.contains("+"))
        }
        for address in ["file:///tmp/x.ipa","http://example.org","https://user@example.org","https://example.org/#x"] {
            XCTAssertNil(PhoneActions.sideStore(.install, url: try XCTUnwrap(URL(string: address))))
        }
    }

    func testShortcutDoesNotPassInput() throws {
        let name = "Caffè + note & testo"
        let url = try XCTUnwrap(PhoneActions.shortcut(name))
        let parts = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))
        XCTAssertEqual(parts.host, "run-shortcut")
        XCTAssertEqual(parts.queryItems, [URLQueryItem(name: "name", value: name)])
        XCTAssertNil(PhoneActions.shortcut("  "))
        XCTAssertNil(PhoneActions.shortcut("a\nb"))
    }

    func testQueuePreservesOtherAppsAndRejectsUnreadableFile() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let other = RenewalRequest(id: "org.example", created: 1)
        try RenewalRequest.write([other], to: url)
        for t in [10.0, 20.0] {
            try RenewalRequest.queueStore(at: url, now: Date(timeIntervalSince1970: t))
        }
        XCTAssertEqual(try RenewalRequest.read(from: url), [
            other, RenewalRequest(id: RenewalRequest.storeID, created: 20)
        ])
        let bad = Data("invalid".utf8)
        try bad.write(to: url)
        XCTAssertThrowsError(try RenewalRequest.queueStore(at: url, now: Date()))
        XCTAssertEqual(try Data(contentsOf: url), bad)
    }
}
