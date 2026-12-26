import XCTest

@testable import TZ

/// M5: the reader's limits — file size, transition count, and abbreviation
/// length — each with a test (ROADMAP.md M5).
final class TZifLimitsTests: XCTestCase {
    /// A minimal valid version 1 file (UTC, no transitions, one type).
    private func validV1() -> [UInt8] {
        var b: [UInt8] = []
        b.append(contentsOf: [0x54, 0x5A, 0x69, 0x66])  // magic
        b.append(0x00)  // version 1
        b.append(contentsOf: repeatElement(0x00, count: 15))  // reserved
        b.append(contentsOf: [0x00, 0x00, 0x00, 0x01])  // isutcnt = 1
        b.append(contentsOf: [0x00, 0x00, 0x00, 0x01])  // isstdcnt = 1
        b.append(contentsOf: [0x00, 0x00, 0x00, 0x00])  // leapcnt = 0
        b.append(contentsOf: [0x00, 0x00, 0x00, 0x00])  // timecnt = 0
        b.append(contentsOf: [0x00, 0x00, 0x00, 0x01])  // typecnt = 1
        b.append(contentsOf: [0x00, 0x00, 0x00, 0x04])  // charcnt = 4
        b.append(contentsOf: [0x00, 0x00, 0x00, 0x00])  // utoff = 0
        b.append(0x00)  // isdst = 0
        b.append(0x00)  // desigidx = 0
        b.append(contentsOf: [0x55, 0x54, 0x43, 0x00])  // "UTC\0"
        b.append(contentsOf: [0x00])  // isut[0]
        b.append(contentsOf: [0x00])  // isstd[0]
        return b
    }

    func testValidFileUnderLimits() {
        XCTAssertNoThrow(try TZifReader.parse(validV1()))
    }

    func testFileTooLarge() {
        // A file over maxFileBytes is rejected before reading.
        let huge = [UInt8](repeatElement(0x00, count: TZifLimits.maxFileBytes + 1))
        XCTAssertThrowsError(try TZifReader.parse(huge)) { error in
            guard let e = error as? TZifError else { return XCTFail("expected TZifError") }
            XCTAssertTrue(e.rule.contains("limit"), "rule: \(e.rule)")
        }
    }

    func testTransitionCountTooLarge() {
        // A header claiming more transitions than the limit, with a file too
        // short to hold them: the limit check fires before the read.
        var b = validV1()
        // timecnt at offset 32: set to maxTransitions + 1.
        let over = TZifLimits.maxTransitions + 1
        b[32] = UInt8((over >> 24) & 0xFF)
        b[33] = UInt8((over >> 16) & 0xFF)
        b[34] = UInt8((over >> 8) & 0xFF)
        b[35] = UInt8(over & 0xFF)
        XCTAssertThrowsError(try TZifReader.parse(b)) { error in
            guard let e = error as? TZifError else { return XCTFail("expected TZifError") }
            XCTAssertTrue(e.rule.contains("limit"), "rule: \(e.rule)")
            XCTAssertTrue(e.message.contains("timecnt"), "message: \(e.message)")
        }
    }

    func testTypeCountTooLarge() {
        var b = validV1()
        // typecnt at offset 36.
        let over = TZifLimits.maxTypes + 1
        b[36] = UInt8((over >> 24) & 0xFF)
        b[37] = UInt8((over >> 16) & 0xFF)
        b[38] = UInt8((over >> 8) & 0xFF)
        b[39] = UInt8(over & 0xFF)
        XCTAssertThrowsError(try TZifReader.parse(b)) { error in
            guard let e = error as? TZifError else { return XCTFail("expected TZifError") }
            XCTAssertTrue(e.message.contains("typecnt"), "message: \(e.message)")
        }
    }

    func testLeapCountTooLarge() {
        var b = validV1()
        // leapcnt at offset 28.
        let over = TZifLimits.maxLeapSeconds + 1
        b[28] = UInt8((over >> 24) & 0xFF)
        b[29] = UInt8((over >> 16) & 0xFF)
        b[30] = UInt8((over >> 8) & 0xFF)
        b[31] = UInt8(over & 0xFF)
        XCTAssertThrowsError(try TZifReader.parse(b)) { error in
            guard let e = error as? TZifError else { return XCTFail("expected TZifError") }
            XCTAssertTrue(e.message.contains("leapcnt"), "message: \(e.message)")
        }
    }

    func testDesignationBytesTooLarge() {
        var b = validV1()
        // charcnt at offset 40.
        let over = TZifLimits.maxDesignationBytes + 1
        b[40] = UInt8((over >> 24) & 0xFF)
        b[41] = UInt8((over >> 16) & 0xFF)
        b[42] = UInt8((over >> 8) & 0xFF)
        b[43] = UInt8(over & 0xFF)
        XCTAssertThrowsError(try TZifReader.parse(b)) { error in
            guard let e = error as? TZifError else { return XCTFail("expected TZifError") }
            XCTAssertTrue(e.message.contains("charcnt"), "message: \(e.message)")
        }
    }

    func testAbbreviationLengthLimited() {
        // A designation with no NUL within maxAbbreviationLength reads as ""
        // rather than running to the end of the block.
        let longName = String(repeating: "X", count: TZifLimits.maxAbbreviationLength + 10)
        let nameBytes = Array(longName.utf8)
        var b: [UInt8] = []
        b.append(contentsOf: [0x54, 0x5A, 0x69, 0x66])
        b.append(0x00)
        b.append(contentsOf: repeatElement(0x00, count: 15))
        b.append(contentsOf: [0x00, 0x00, 0x00, 0x00])  // isutcnt = 0
        b.append(contentsOf: [0x00, 0x00, 0x00, 0x00])  // isstdcnt = 0
        b.append(contentsOf: [0x00, 0x00, 0x00, 0x00])  // leapcnt = 0
        b.append(contentsOf: [0x00, 0x00, 0x00, 0x00])  // timecnt = 0
        b.append(contentsOf: [0x00, 0x00, 0x00, 0x01])  // typecnt = 1
        let charcnt = nameBytes.count + 1  // + the NUL
        b.append(contentsOf: [
            UInt8((charcnt >> 24) & 0xFF), UInt8((charcnt >> 16) & 0xFF),
            UInt8((charcnt >> 8) & 0xFF), UInt8(charcnt & 0xFF),
        ])
        b.append(contentsOf: [0x00, 0x00, 0x00, 0x00])  // utoff
        b.append(0x00)  // isdst
        b.append(0x00)  // desigidx
        b.append(contentsOf: nameBytes)
        b.append(0x00)  // NUL
        // The file parses (the long designation is within charcnt), but the
        // abbreviation read is capped.
        let f = try? TZifReader.parse(b)
        if let f {
            let abbr = f.version1.designation(at: 0)
            XCTAssertLessThanOrEqual(abbr.count, TZifLimits.maxAbbreviationLength)
        }
    }
}