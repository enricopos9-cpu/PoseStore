import XCTest
@testable import PoseCore

final class LoaderRequestTests: XCTestCase {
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
