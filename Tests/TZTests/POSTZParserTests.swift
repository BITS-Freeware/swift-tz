import XCTest

@testable import TZ

/// M2: unit tests for the POSIX TZ string parser, one per rule form and
/// extension (RFC 9636 §3.3.1, §3.3.2).
final class POSTZParserTests: XCTestCase {
    func testStandardOnly() {
        let t = POSTZParser.parse("UTC0")
        XCTAssertEqual(t?.standardName, "UTC")
        XCTAssertEqual(t?.standardOffset, 0)
        XCTAssertNil(t?.daylightName)
        XCTAssertFalse(t!.hasDaylight)
    }

    func testWestOfGreenwichIsPositiveInTheStringNegativeInOffset() {
        // POSIX writes the offset as the hours WEST of Greenwich (positive =
        // west), the opposite of "seconds added to UTC". "HST10" is 10 hours
        // west = UTC-10 (RFC 9636 Appendix B.2: "the offset to UTC is 10:00"
        // and local = UTC - 10h). The parser stores seconds ADDED to UTC, so
        // it negates: standardOffset == -10 * 3600.
        let t = POSTZParser.parse("HST10")
        XCTAssertEqual(t?.standardName, "HST")
        XCTAssertEqual(t?.standardOffset, -10 * 3600)
    }

    func testEastOfGreenwichIsNegativeInTheString() {
        // "CET-1" is 1 hour east = UTC+1. Stored as +3600.
        let t = POSTZParser.parse("CET-1")
        XCTAssertEqual(t?.standardOffset, 3600)
    }

    func testOffsetWithMinutes() {
        // "NST3:30" is 3:30 west = UTC-3:30.
        let t = POSTZParser.parse("NST3:30")
        XCTAssertEqual(t?.standardOffset, -(3 * 3600 + 30 * 60))
    }

    func testRFCExtensionNegativeHourAbbrev() {
        // RFC 9636 §3.3.2 example: "<-03>3<-02>,M3.5.0/-2,M10.5.0/-1".
        // Standard "<-03>" 3h west, DST "<-02>" 2h west.
        let t = POSTZParser.parse("<-03>3<-02>,M3.5.0/-2,M10.5.0/-1")
        XCTAssertEqual(t?.standardName, "-03")
        XCTAssertEqual(t?.standardOffset, -3 * 3600)
        XCTAssertEqual(t?.daylightName, "-02")
        XCTAssertEqual(t?.daylightOffset, -2 * 3600)
        XCTAssertTrue(t!.hasDaylight)
    }

    func testQuotedAbbreviationWithSpaces() {
        let t = POSTZParser.parse("<UTC+0>0")
        XCTAssertEqual(t?.standardName, "UTC+0")
        XCTAssertEqual(t?.standardOffset, 0)
    }

    func testJRule() {
        // "EST5EDT,J1/2" — J1 is Julian day 1 (Jan 1, no leap).
        let t = POSTZParser.parse("EST5EDT,J1/2,J365/2")
        XCTAssertEqual(t?.start?.kind, .julian(1))
        XCTAssertEqual(t?.end?.kind, .julian(365))
    }

    func testZeroBasedRule() {
        // "EST5EDT,0/2,365/2" — zero-based day 0 (Jan 1, leap counted).
        let t = POSTZParser.parse("EST5EDT,0/2,365/2")
        XCTAssertEqual(t?.start?.kind, .zeroBased(0))
        XCTAssertEqual(t?.end?.kind, .zeroBased(365))
    }

    func testMRule() {
        // "EST5EDT,M3.2.0/2,M11.1.0/2" — US DST.
        let t = POSTZParser.parse("EST5EDT,M3.2.0/2,M11.1.0/2")
        XCTAssertEqual(t?.start?.kind, .monthWeekDay(3, 2, 0))
        XCTAssertEqual(t?.end?.kind, .monthWeekDay(11, 1, 0))
        XCTAssertEqual(t?.start?.time, 2 * 3600)
    }

    func testDefaultRuleTimeIsTwoAM() {
        // No /time: the default local time is 02:00:00.
        let t = POSTZParser.parse("EST5EDT,M3.2.0,M11.1.0")
        XCTAssertEqual(t?.start?.time, 7200)
        XCTAssertEqual(t?.end?.time, 7200)
    }

    func testAllYearDST() {
        // RFC 9636 §3.3.1: "XXX3EDT4,0/0,J365/23" — DST offset (4) is west
        // of standard (3), so DST is in effect all year.
        let t = POSTZParser.parse("XXX3EDT4,0/0,J365/23")
        XCTAssertEqual(t?.standardName, "XXX")
        XCTAssertEqual(t?.standardOffset, -3 * 3600)
        XCTAssertEqual(t?.daylightName, "EDT")
        XCTAssertEqual(t?.daylightOffset, -4 * 3600)
        XCTAssertEqual(t?.start?.kind, .zeroBased(0))
        XCTAssertEqual(t?.end?.kind, .julian(365))
    }

    func testMalformedReturnsNil() {
        XCTAssertNil(POSTZParser.parse(""))
        XCTAssertNil(POSTZParser.parse("UTC"))       // no offset
        XCTAssertNil(POSTZParser.parse("UT0"))       // name too short
        XCTAssertNil(POSTZParser.parse("UTC0garbage"))  // trailing garbage
    }
}