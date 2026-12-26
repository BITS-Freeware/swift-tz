import XCTest

@testable import TZ

/// M1: the RFC 9636 Appendix B example files must read byte-exact.
///
/// The examples are extracted from the RFC's annotated hex dumps by
/// `scripts/extract-rfc-examples.py` and committed under RFCExamples/.
final class RFCExampleTests: XCTestCase {
    private func exampleURL(_ name: String) throws -> URL {
        // `.copy("RFCExamples")` keeps the directory: the bundle holds
        // RFCExamples/<name>.tzif.
        let dir = try XCTUnwrap(
            Bundle.module.url(forResource: "RFCExamples", withExtension: nil),
            "missing RFCExamples directory")
        return dir.appendingPathComponent("\(name).tzif")
    }

    func testB1Version1UTC() throws {
        let f = try TZifReader.parse(contentsOf: try exampleURL("rfc9636-B1"))
        XCTAssertEqual(f.version, 1)
        XCTAssertNil(f.version2)
        XCTAssertNil(f.tzString)
        // B.1: UTC with leap seconds, no transitions, one type.
        XCTAssertEqual(f.version1.transitionTimes.count, 0)
        XCTAssertEqual(f.version1.types.count, 1)
        XCTAssertEqual(f.version1.types[0].utoff, 0)
        XCTAssertFalse(f.version1.types[0].isDST)
        XCTAssertEqual(f.version1.designations, [0x55, 0x54, 0x43, 0x00])  // "UTC\0"
        XCTAssertEqual(f.version1.leapSeconds.count, 27)
        // The first leap second is 1972-06-30T23:59:60Z, correction 1.
        XCTAssertEqual(f.version1.leapSeconds[0].occurrence, 78796800)
        XCTAssertEqual(f.version1.leapSeconds[0].correction, 1)
    }

    func testB2Version2Honolulu() throws {
        let f = try TZifReader.parse(contentsOf: try exampleURL("rfc9636-B2"))
        XCTAssertEqual(f.version, 2)
        XCTAssertNotNil(f.version2)
        // Honolulu has transitions and a TZ string.
        XCTAssertGreaterThan(f.version2!.transitionTimes.count, 0)
        XCTAssertNotNil(f.tzString)
    }

    func testB3TruncatedVersion2Johnston() throws {
        let f = try TZifReader.parse(contentsOf: try exampleURL("rfc9636-B3"))
        XCTAssertEqual(f.version, 2)
        // B.3: the version 1 header is a placeholder (all counts zero except
        // typecnt and charcnt are 1); the TZ string is empty.
        XCTAssertEqual(f.version1.types.count, 1)
        XCTAssertEqual(f.tzString, "")
    }

    func testB4TruncatedVersion3Jerusalem() throws {
        let f = try TZifReader.parse(contentsOf: try exampleURL("rfc9636-B4"))
        XCTAssertEqual(f.version, 3)
        XCTAssertNotNil(f.version2)
    }

    func testB5TruncatedVersion4London() throws {
        let f = try TZifReader.parse(contentsOf: try exampleURL("rfc9636-B5"))
        XCTAssertEqual(f.version, 4)
        XCTAssertNotNil(f.version2)
    }
}