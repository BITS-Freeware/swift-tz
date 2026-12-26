import XCTest

@testable import TZ

/// M2: the POSIX TZ evaluator — offset at an instant and transitions in a
/// year — checked against known instants.
final class POSTZEvaluatorTests: XCTestCase {
    private func us() -> POSTZString {
        POSTZParser.parse("EST5EDT,M3.2.0/2,M11.1.0/2")!
    }

    func testStandardOffsetInWinter() {
        // 2024-01-15T12:00:00Z: EST, -5h.
        let utc = Int64(1705320000)
        let r = POSTZEvaluator.offset(at: utc, in: us())
        XCTAssertEqual(r.offset, -5 * 3600)
        XCTAssertEqual(r.abbr, "EST")
        XCTAssertFalse(r.isDST)
    }

    func testDaylightOffsetInSummer() {
        // 2024-07-15T12:00:00Z: EDT, -4h.
        let utc = Int64(1721044800)
        let r = POSTZEvaluator.offset(at: utc, in: us())
        XCTAssertEqual(r.offset, -4 * 3600)
        XCTAssertEqual(r.abbr, "EDT")
        XCTAssertTrue(r.isDST)
    }

    func testNoDSTStringIsConstant() {
        let t = POSTZParser.parse("HST10")!
        let r = POSTZEvaluator.offset(at: 1721044800, in: t)
        XCTAssertEqual(r.offset, -10 * 3600)
        XCTAssertEqual(r.abbr, "HST")
        XCTAssertFalse(r.isDST)
    }

    func testUSTransitionsIn2024() {
        // 2024: DST starts Mar 10 02:00 local EST = 07:00 UTC;
        // ends Nov 3 02:00 local EDT = 06:00 UTC.
        let tr = POSTZEvaluator.transitions(inYear: 2024, tz: us())
        XCTAssertEqual(tr.count, 2)
        // Mar 10 2024 07:00 UTC.
        let mar10 = Int64(1710054000)
        // Nov 3 2024 06:00 UTC.
        let nov3 = Int64(1730613600)
        XCTAssertEqual(tr[0].utc, mar10)
        XCTAssertTrue(tr[0].isDST)
        XCTAssertEqual(tr[1].utc, nov3)
        XCTAssertFalse(tr[1].isDST)
    }

    func testSouthernHemisphereWraps() {
        // Australia/Sydney-equivalent: "AEST-10AEDT-11,M10.1.0/2,M4.1.0/3".
        // DST (AEDT, -11) is west of standard (AEST, -10)? -11 < -10, yes.
        // Wait: AEDT is UTC+11, AEST is UTC+10. In "seconds added" terms
        // AEDT = +11*3600, AEST = +10*3600. But the POSIX string writes the
        // offset as hours WEST: AEST-10 means... the string "AEST-10" has
        // offset -10 (east), stored as +10*3600. AEDT-11 stored as +11*3600.
        // DST (+11) is EAST of standard (+10), not west. So isAllYearDST is
        // false (correct — it's a normal DST zone).
        let t = POSTZParser.parse("AEST-10AEDT-11,M10.1.0/2,M4.1.0/3")!
        XCTAssertEqual(t.standardOffset, 10 * 3600)
        XCTAssertEqual(t.daylightOffset, 11 * 3600)
        // Southern hemisphere: DST in Oct–Apr.
        // 2024-01-15: DST (AEDT).
        let jan = Int64(1705320000)
        let rj = POSTZEvaluator.offset(at: jan, in: t)
        XCTAssertTrue(rj.isDST, "January should be DST in the southern hemisphere")
        // 2024-07-15: standard (AEST).
        let jul = Int64(1721044800)
        let r = POSTZEvaluator.offset(at: jul, in: t)
        XCTAssertFalse(r.isDST, "July should be standard in the southern hemisphere")
    }

    func testAllYearDST() {
        // RFC 9636 §3.3.1 example: "XXX3EDT4,0/0,J365/23" — DST all year.
        let t = POSTZParser.parse("XXX3EDT4,0/0,J365/23")!
        XCTAssertTrue(POSTZEvaluator.isAllYearDST(t))
        let r = POSTZEvaluator.offset(at: 1721044800, in: t)
        XCTAssertTrue(r.isDST)
        XCTAssertEqual(r.abbr, "EDT")
    }
}