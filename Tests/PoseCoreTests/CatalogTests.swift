import XCTest
@testable import PoseCore

final class CatalogTests: XCTestCase {
    let entry = """
    Package: org.example.theme
    Version: 1.0
    Architecture: all
    Description: Theme
     Second line
    Depends: base,
     icons
    Size: 3
    SHA256: ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad
    """

    func testVariantsAndMalformedFields() throws {
        let variants = entry + "\n\n" + entry.replacingOccurrences(of: "1.0", with: "1.1")
        let rows = try Catalog.parse(Data(variants.replacingOccurrences(of: "\n", with: "\r\n").utf8))
        XCTAssertEqual(rows.count, 2)
        XCTAssertEqual(rows[0].summary, "Theme\nSecond line")
        XCTAssertEqual(rows[0].depends, "base, icons")
        for invalid in ["", entry + "\nsize: 4", entry + "\n\n" + entry, entry + "x", "Package: a"] {
            XCTAssertThrowsError(try Catalog.parse(Data(invalid.utf8)))
        }
    }

    func testOfflineAndFailedReplacement() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appendingPathComponent("Packages")
        let saved = root.appendingPathComponent("cache")
        let catalog = Catalog(location: saved)
        try Data(entry.utf8).write(to: source)
        let rows = try await catalog.read(source)
        let row = try XCTUnwrap(rows.first)
        try Data("abc".utf8).write(to: source)
        try await catalog.verify(source, item: row)
        do {
            _ = try await catalog.read(source)
            XCTFail("Accepted invalid replacement")
        } catch CatalogError.invalid {}
        let reopened = try await Catalog(location: saved).read()
        XCTAssertEqual(reopened, rows)
        try Data("abd".utf8).write(to: source)
        do {
            try await catalog.verify(source, item: row)
            XCTFail("Accepted different content")
        } catch CatalogError.mismatch {}
    }
}
