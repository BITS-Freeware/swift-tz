import XCTest

@testable import TZ

/// M1: hand-built bad TZif files, each breaking one RFC 9636 rule, must
/// fail with an error naming the offset and the rule — never crash or hang.
///
/// The files are built byte by byte here so each test pins one rule.
final class TZifBadFileTests: XCTestCase {
    /// A minimal valid version 1 file: UTC, no transitions, no leap seconds,
    /// one time type ("UTC"), one designation.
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
        b.append(contentsOf: [0x00])  // isut[0] = 0
        b.append(contentsOf: [0x00])  // isstd[0] = 0
        return b
    }

    private func expectError(_ bytes: [UInt8], rule: String, offset: Int,
                             file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertThrowsError(try TZifReader.parse(bytes), file: file, line: line) { error in
            guard let e = error as? TZifError else {
                XCTFail("expected TZifError, got \(error)", file: file, line: line)
                return
            }
            // M7 gate 5: the error must give the offset and the RFC section,
            // not only its message.
            XCTAssertEqual(e.offset, offset, "error offset", file: file, line: line)
            XCTAssertTrue(e.rule.contains("RFC 9636"), "error rule \(e.rule) does not name RFC 9636",
                          file: file, line: line)
            XCTAssertTrue(e.rule.contains(rule), "error rule \(e.rule) does not mention \(rule)",
                          file: file, line: line)
        }
    }

    func testBadMagic() {
        var b = validV1()
        b[0] = 0x55  // 'U' instead of 'T'
        expectError(b, rule: "§3.1", offset: 0)
    }

    func testBadVersion() {
        var b = validV1()
        b[4] = 0x05  // not 1, 2, 3, or 4
        expectError(b, rule: "§3.1", offset: 4)
    }

    func testZeroTypecnt() {
        var b = validV1()
        // typecnt at offset 36.
        b[36] = 0; b[37] = 0; b[38] = 0; b[39] = 0
        expectError(b, rule: "§3.1", offset: 36)
    }

    func testZeroCharcnt() {
        var b = validV1()
        // charcnt at offset 40.
        b[40] = 0; b[41] = 0; b[42] = 0; b[43] = 0
        expectError(b, rule: "§3.1", offset: 40)
    }

    func testIsutcntNotZeroOrTypecnt() {
        var b = validV1()
        // isutcnt at offset 20: set to 2 while typecnt is 1.
        b[20] = 0; b[21] = 0; b[22] = 0; b[23] = 2
        expectError(b, rule: "§3.1", offset: 24)
    }

    func testIsstdcntNotZeroOrTypecnt() {
        var b = validV1()
        // isstdcnt at offset 24: set to 2 while typecnt is 1.
        b[24] = 0; b[25] = 0; b[26] = 0; b[27] = 2
        expectError(b, rule: "§3.1", offset: 28)
    }

    func testTruncatedFile() {
        var b = validV1()
        b.removeLast(3)  // cut into the indicators
        expectError(b, rule: "§3.2", offset: 50)
    }

    func testTrailingOctets() {
        var b = validV1()
        b.append(0xFF)  // one octet too many
        expectError(b, rule: "§3.1", offset: 56)
    }

    func testUnsortedTransitionTimes() {
        // A version 1 file with two transitions out of order.
        var b: [UInt8] = []
        b.append(contentsOf: [0x54, 0x5A, 0x69, 0x66])
        b.append(0x00)
        b.append(contentsOf: repeatElement(0x00, count: 15))
        b.append(contentsOf: [0x00, 0x00, 0x00, 0x00])  // isutcnt = 0
        b.append(contentsOf: [0x00, 0x00, 0x00, 0x00])  // isstdcnt = 0
        b.append(contentsOf: [0x00, 0x00, 0x00, 0x00])  // leapcnt = 0
        b.append(contentsOf: [0x00, 0x00, 0x00, 0x02])  // timecnt = 2
        b.append(contentsOf: [0x00, 0x00, 0x00, 0x01])  // typecnt = 1
        b.append(contentsOf: [0x00, 0x00, 0x00, 0x04])  // charcnt = 4
        // transition times: 100 then 50 (descending — invalid).
        b.append(contentsOf: [0x00, 0x00, 0x00, 0x64])
        b.append(contentsOf: [0x00, 0x00, 0x00, 0x32])
        b.append(0x00)  // transition type 0
        b.append(0x00)
        b.append(contentsOf: [0x00, 0x00, 0x00, 0x00])  // utoff
        b.append(0x00)  // isdst
        b.append(0x00)  // desigidx
        b.append(contentsOf: [0x55, 0x54, 0x43, 0x00])
        expectError(b, rule: "§3.2", offset: 48)
    }

    func testTransitionTypeOutOfRange() {
        // typecnt = 1 but a transition type index of 1.
        var b: [UInt8] = []
        b.append(contentsOf: [0x54, 0x5A, 0x69, 0x66])
        b.append(0x00)
        b.append(contentsOf: repeatElement(0x00, count: 15))
        b.append(contentsOf: [0x00, 0x00, 0x00, 0x00])
        b.append(contentsOf: [0x00, 0x00, 0x00, 0x00])
        b.append(contentsOf: [0x00, 0x00, 0x00, 0x00])
        b.append(contentsOf: [0x00, 0x00, 0x00, 0x01])  // timecnt = 1
        b.append(contentsOf: [0x00, 0x00, 0x00, 0x01])  // typecnt = 1
        b.append(contentsOf: [0x00, 0x00, 0x00, 0x04])  // charcnt = 4
        b.append(contentsOf: [0x00, 0x00, 0x00, 0x64])  // trans time 100
        b.append(0x01)  // transition type 1 (out of range, typecnt = 1)
        b.append(contentsOf: [0x00, 0x00, 0x00, 0x00])
        b.append(0x00)
        b.append(0x00)
        b.append(contentsOf: [0x55, 0x54, 0x43, 0x00])
        expectError(b, rule: "§3.2", offset: 48)
    }

    func testDesignationNotNULTerminated() {
        // charcnt = 4 but the designations are "UTC" with no trailing NUL.
        var b = validV1()
        b[40] = 0; b[41] = 0; b[42] = 0; b[43] = 3  // charcnt = 3
        // Overwrite the designation "UTC\0" with "UTC" (no NUL) — but charcnt
        // is now 3, so the block is 3 octets "UTC" and then the indicators
        // shift. Simpler: keep charcnt 4 but drop the NUL.
        var c = validV1()
        c[40] = 0; c[41] = 0; c[42] = 0; c[43] = 4  // charcnt = 4
        c[50] = 0x55; c[51] = 0x54; c[52] = 0x43; c[53] = 0x44  // "UTCD" no NUL
        expectError(c, rule: "§3.2", offset: 50)
        _ = b
    }

    func testLeapSecondCorrectionsNotAdjacent() {
        // Two leap seconds whose corrections differ by more than 1.
        var b: [UInt8] = []
        b.append(contentsOf: [0x54, 0x5A, 0x69, 0x66])
        b.append(0x00)
        b.append(contentsOf: repeatElement(0x00, count: 15))
        b.append(contentsOf: [0x00, 0x00, 0x00, 0x00])
        b.append(contentsOf: [0x00, 0x00, 0x00, 0x00])
        b.append(contentsOf: [0x00, 0x00, 0x00, 0x02])  // leapcnt = 2
        b.append(contentsOf: [0x00, 0x00, 0x00, 0x00])
        b.append(contentsOf: [0x00, 0x00, 0x00, 0x01])  // typecnt = 1
        b.append(contentsOf: [0x00, 0x00, 0x00, 0x04])  // charcnt = 4
        b.append(contentsOf: [0x00, 0x00, 0x00, 0x00])
        b.append(0x00)
        b.append(0x00)
        b.append(contentsOf: [0x55, 0x54, 0x43, 0x00])
        // leap second 0: occurrence 78796800, correction 1.
        b.append(contentsOf: [0x04, 0xB2, 0x58, 0x00])
        b.append(contentsOf: [0x00, 0x00, 0x00, 0x01])
        // leap second 1: occurrence 94694401, correction 5 (differs by 4).
        b.append(contentsOf: [0x05, 0xA4, 0xEC, 0x01])
        b.append(contentsOf: [0x00, 0x00, 0x00, 0x05])
        expectError(b, rule: "§3.2", offset: 62)
    }

    func testValidV1Parses() {
        // Sanity: the baseline file parses.
        XCTAssertNoThrow(try TZifReader.parse(validV1()))
    }
}