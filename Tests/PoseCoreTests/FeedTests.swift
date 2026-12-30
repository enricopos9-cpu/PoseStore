import XCTest
@testable import PoseCore

final class FeedTests: XCTestCase {
    let source = URL(string: "https://example.org/apps.json")!
    let sample = """
    {"name":"Demo","apps":[
      {"name":"One","bundleIdentifier":"org.one","versions":[
        {"version":"3.0","minOSVersion":"26.0","downloadURL":"https://example.org/a.ipa"},
        {"version":"2.10","maxOSVersion":"18.9","downloadURL":"https://example.org/b.ipa"}]},
      {"name":"Two","bundleIdentifier":"org.two","version":"1","downloadURL":"https://example.org/c.ipa"},
      {"name":"Bad","bundleIdentifier":"org.bad","version":"1","downloadURL":"file:///tmp/x.ipa"}
    ]}
    """

    func testCompatibleUpdatesAndLegacy() throws {
        let feed = try Feed.parse(Data(sample.utf8), url: source)
        XCTAssertEqual(feed.apps.count, 2)
        let app = feed.apps[0]
        XCTAssertEqual(app.update(local: [app.id:"2.9"], os: "18.1"), "2.10")
        XCTAssertEqual(app.update(local: [app.id:"2.9"], os: "26.0"), "3.0")
        XCTAssertNil(app.update(local: [app.id:"3.1"], os: "26.1"))
        XCTAssertNil(app.update(local: [:], os: "26.1"))
        XCTAssertEqual(feed.apps[1].versions.first?.version, "1")
        let cache = try JSONEncoder().encode(feed)
        XCTAssertEqual(try JSONDecoder().decode(Feed.self, from: cache).apps, feed.apps)
    }

    func testRejectInvalidSourceAndMetadata() throws {
        for address in ["http://example.org", "https://user@example.org", "file:///tmp/source"] {
            XCTAssertThrowsError(try Feed.parse(Data(sample.utf8), url: XCTUnwrap(URL(string: address))))
        }
        XCTAssertThrowsError(try Feed.parse(Data("{}".utf8), url: source))
        let release = Release(version: "1", downloadURL: source, minOSVersion: nil,
                              maxOSVersion: nil, localizedDescription: nil, sha256: "abc")
        let info = PackageInfo(name: "App", bundle: "org.app", version: "1", minimum: nil,
                               expires: nil, bytes: 42, access: nil)
        XCTAssertThrowsError(try release.check(info, bundle: "other", digest: "abc"))
        XCTAssertThrowsError(try release.check(info, bundle: "org.app", digest: "def"))
        XCTAssertNoThrow(try release.check(info, bundle: "org.app", digest: "abc"))
    }
}
