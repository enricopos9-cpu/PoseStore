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

    func testRepairIndexAndDiscardInterruptedImport() async throws {
        let root = dir.appendingPathComponent("local")
        let library = Library(root: root)
        try await library.add(archive())
        let before = try await library.items()
        let record = try XCTUnwrap(before.first)
        let index = record.file.deletingLastPathComponent().appendingPathComponent("info.json")
        try Data([0]).write(to: index)
        let partial = root.appendingPathComponent(".incoming-test")
        try FileManager.default.createDirectory(at: partial, withIntermediateDirectories: false)
        let scan = try await library.scan()
        XCTAssertEqual(scan.repaired, 1)
        XCTAssertEqual(scan.records.first?.info, record.info)
        XCTAssertFalse(FileManager.default.fileExists(atPath: partial.path))
        let reopened = try await library.scan()
        XCTAssertEqual(reopened.repaired, 0)
    }

    func testAlteredCopyIsIsolatedUntilRestored() async throws {
        let root = dir.appendingPathComponent("local")
        let library = Library(root: root)
        let url = try archive()
        try await library.add(url)
        let before = try await library.items()
        let record = try XCTUnwrap(before.first)
        var data = try Data(contentsOf: url)
        data[0] ^= 1
        try data.write(to: record.file)
        let other = dir.appendingPathComponent("other.ipa")
        try FileManager.default.moveItem(at: url, to: other)
        try await library.add(archive(extra: "other.txt"))
        let scan = try await library.scan(verify: true)
        XCTAssertEqual(scan.records.count, 1)
        XCTAssertEqual(scan.problems.count, 1)
        let reopened = try await library.items()
        XCTAssertEqual(reopened.count, 1)
        try await library.add(other)
        let restored = try await library.scan(verify: true)
        XCTAssertEqual(restored.records.count, 2)
        XCTAssertTrue(restored.problems.isEmpty)
    }

    func testExportIsRepeatableAndNeverOverwritesDifferentData() async throws {
        let documents = dir.appendingPathComponent("Documents")
        let library = Library(root: dir.appendingPathComponent("local"))
        let source = try archive()
        try await library.add(source)
        let records = try await library.items()
        let record = try XCTUnwrap(records.first)
        let file = try await library.export(record, to: documents)
        let again = try await library.export(record, to: documents)
        XCTAssertEqual(file, again)
        XCTAssertEqual(try Data(contentsOf: file), try Data(contentsOf: source))
        let other = Data([1, 2, 3])
        try other.write(to: file)
        do {
            _ = try await library.export(record, to: documents)
            XCTFail("Conflicting export accepted")
        } catch TransferError.conflict {}
        XCTAssertEqual(try Data(contentsOf: file), other)
        try FileManager.default.removeItem(at: file)
        try other.write(to: record.file)
        do {
            _ = try await library.export(record, to: documents)
            XCTFail("Changed source accepted")
        } catch InspectionError.changed {}
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }

    func testPrivacyComparisonRequiresSameBundleAndKnownBaseline() {
        func info(_ bundle: String, _ access: [String]?) -> PackageInfo {
            PackageInfo(name: "App", bundle: bundle, version: "1", minimum: nil,
                        expires: nil, bytes: 42, access: access)
        }
        let fields = ["NSCameraUsageDescription": "Scan", "NSMicrophoneUsageDescription": "Voice",
                      "CFBundleName": "App"]
        let current = info("a", PackageInfo.declarations(fields))
        XCTAssertEqual(current.additions(since: info("a", ["Fotocamera"])), Set(["Microfono"]))
        XCTAssertNil(current.additions(since: info("b", [])))
        XCTAssertNil(current.additions(since: info("a", nil)))
    }
}
