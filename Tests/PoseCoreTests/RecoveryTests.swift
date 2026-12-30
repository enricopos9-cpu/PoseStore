import XCTest
@testable import PoseCore

final class RecoveryTests: XCTestCase {
    func testRemedies() {
        XCTAssertTrue(Remedy(URLError(.timedOut)).retry)
        XCTAssertFalse(Remedy(URLError(.serverCertificateUntrusted)).retry)
        XCTAssertFalse(Remedy(FeedError.mismatch).retry)
        XCTAssertFalse(Remedy(InspectionError.duplicate).retry)
        XCTAssertTrue(Remedy(InspectionError.space).retry)
    }

    func testRequestFormat() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let rows = [RenewalRequest(id: "org.test", created: 12345)]
        try RenewalRequest.write(rows, to: url)
        let data = try Data(contentsOf: url)
        XCTAssertEqual(try JSONDecoder().decode([RenewalRequest].self, from: data), rows)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        XCTAssertEqual(Set(object[0].keys), ["id", "created"])
    }
}
