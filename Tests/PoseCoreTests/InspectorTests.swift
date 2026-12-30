import XCTest
import ZIPFoundation
@testable import PoseCore

final class InspectorTests: XCTestCase {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let base = "Payload/Demo.app/"

    override func setUpWithError() throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: dir)
    }

    private func archive(executable: Bool = true, extra: String? = nil) throws -> URL {
        let url = dir.appendingPathComponent("Demo.ipa")
        let writer = try Archive(url: url, accessMode: .create)
        let info = try PropertyListSerialization.data(fromPropertyList: [
            "CFBundleIdentifier": "example.demo", "CFBundleExecutable": "Demo",
            "CFBundleName": "Demo", "CFBundleShortVersionString": "1.5"
        ], format: .binary, options: 0)
        var entries = [(base + "Info.plist", info)]
        if executable { entries.append((base + "Demo", Data([1, 2, 3]))) }
        if let extra { entries.append((extra, info)) }
        for (path, data) in entries {
            try writer.addEntry(with: path, type: .file, uncompressedSize: Int64(data.count),
                                compressionMethod: .deflate) { position, size in
                let start = Int(position)
                return data.subdata(in: start..<min(start + size, data.count))
            }
        }
        return url
    }

    func testReadPackage() throws {
        let info = try Inspector.inspect(archive())
        XCTAssertEqual(info.bundle, "example.demo")
        XCTAssertEqual(info.version, "1.5")
        XCTAssertNil(info.expires)
    }

    func testNoExecutable() throws {
        let url = try archive(executable: false)
        XCTAssertThrowsError(try Inspector.inspect(url))
    }

    func testTwoMainApps() throws {
        let url = try archive(extra: "Payload/Other.app/Info.plist")
        XCTAssertThrowsError(try Inspector.inspect(url))
    }

    func testUnsafePath() throws {
        let url = try archive(extra: "Payload/../other")
        XCTAssertThrowsError(try Inspector.inspect(url))
    }

    func testExpiry() throws {
        let date = Date(timeIntervalSince1970: 1_900_000_000)
        let plist = try PropertyListSerialization.data(fromPropertyList: ["ExpirationDate": date],
                                                       format: .xml, options: 0)
        XCTAssertEqual(Inspector.profileExpiry(Data([1, 2]) + plist + Data([3])), date)
        XCTAssertNil(Inspector.profileExpiry(Data([1])))
    }

    func testReopenAndDeleteOnlyCopy() async throws {
        let root = dir.appendingPathComponent("local")
        let library = Library(root: root)
        let url = try archive()
        try await library.add(url)
        do {
            try await library.add(url)
            XCTFail("Duplicate accepted")
        } catch InspectionError.duplicate {}
        let records = try await Library(root: root).items()
        XCTAssertEqual(records.count, 1)
        try await library.remove(XCTUnwrap(records.first))
        let after = try await library.items()
        XCTAssertTrue(after.isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
    }
}
