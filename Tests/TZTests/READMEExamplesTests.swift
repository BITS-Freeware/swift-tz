import XCTest

@testable import TZ
@testable import TZData

/// The README's examples, verified against the real API (ROADMAP.md M6:
/// "README API guide with examples verified against the real API by a
/// test"). Every snippet in README.md must compile and produce the values
/// shown here.
final class READMEExamplesTests: XCTestCase {
    func testDatabaseLoad() throws {
        let db = try Database.load()
        XCTAssertEqual(db.names.count, 598)
        let berlin = db.zone(named: "Europe/Berlin")!
        XCTAssertNotNil(berlin)
    }

    func testUTCToLocal() throws {
        let db = try Database.load()
        let berlin = db.zone(named: "Europe/Berlin")!
        let lt = berlin.localTime(at: 1721044800)  // 2024-07-15T12:00:00Z
        XCTAssertEqual(lt.offset, 7200)
        XCTAssertEqual(lt.abbreviation, "CEST")
        XCTAssertTrue(lt.isDST)
    }

    func testLocalToUTCResolve() throws {
        let db = try Database.load()
        let berlin = db.zone(named: "Europe/Berlin")!
        // 2024-03-31T02:30 local Berlin does not exist (spring forward).
        switch berlin.resolve(1711852200) {
        case .instant:
            XCTFail("expected a gap")
        case .gap:
            break
        case .overlap:
            XCTFail("expected a gap")
        }
    }

    func testLocalToUTCChoice() throws {
        let db = try Database.load()
        let berlin = db.zone(named: "Europe/Berlin")!
        // A unique instant: 2024-07-15T12:00 local Berlin (CEST) = 10:00 UTC.
        let utc = try berlin.localToUTC(1721041200, choice: .compatible)
        XCTAssertEqual(utc, 1721041200 - 7200)
    }

    func testTZifReaderAndParser() throws {
        // The reader parses a compiled zone.
        let db = try Database.load()
        let berlin = db.zone(named: "Europe/Berlin")!
        XCTAssertGreaterThan(berlin.file.effective.transitionTimes.count, 0)
        // The parser reads a POSIX TZ string.
        let tz = POSTZParser.parse("CET-2CEST,M3.5.0/2,M10.5.0/3")
        XCTAssertNotNil(tz)
        XCTAssertEqual(tz?.standardName, "CET")
    }
}