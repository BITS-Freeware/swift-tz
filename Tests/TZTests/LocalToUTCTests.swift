import XCTest

@testable import TZ
@testable import TZData

/// M4: local to UTC — every local time maps to zero, one, or two instants;
/// the disambiguation choices pick one or report the gap or overlap.
final class LocalToUTCTests: XCTestCase {
    private func zone(_ name: String) throws -> Zone {
        let root = try XCTUnwrap(
            TZData.bundle.url(forResource: "Resources", withExtension: nil)?
                .appendingPathComponent("zoneinfo"))
        let url = root.appendingPathComponent(name)
        let bytes = [UInt8](try Data(contentsOf: url))
        return try Zone(name: name, bytes: bytes)
    }

    /// A local time that maps to a unique instant: 2024-07-15T12:00 local
    /// New York (EDT, -4) is 16:00 UTC.
    func testUniqueInstant() throws {
        let ny = try zone("America/New_York")
        // 2024-07-15T12:00:00-04:00 = 16:00 UTC = 1721059200.
        let local = Int64(1721059200)  // 16:00 UTC read as naive local
        // Wait: local is the WALL time. 12:00 local EDT. The wall time as a
        // naive count is 2024-07-15T12:00:00 = 1721044800 - 4*3600? No.
        // The local wall time 12:00 on 2024-07-15 as a naive UTC count is
        // 1721044800 (which is 2024-07-15T12:00:00Z). But EDT is -4, so the
        // instant is 12:00 + 4h = 16:00 UTC = 1721059200.
        let r = ny.resolve(1721044800)
        guard case .instant(let utc) = r else {
            return XCTFail("expected an instant, got \(r)")
        }
        XCTAssertEqual(utc, 1721059200)
    }

    /// A gap: 2024-03-10T02:30 local New York does not exist (clocks jump
    /// from 02:00 EST to 03:00 EDT).
    func testGap() throws {
        let ny = try zone("America/New_York")
        // 2024-03-10T02:30 local as a naive count = 1710037800.
        let r = ny.resolve(1710037800)
        guard case .gap = r else {
            return XCTFail("expected a gap, got \(r)")
        }
        // reject throws.
        XCTAssertThrowsError(try ny.localToUTC(1710037800, choice: .reject))
        // compatible/earlier/later resolve.
        XCTAssertNoThrow(try ny.localToUTC(1710037800, choice: .compatible))
    }

    /// An overlap: 2024-11-03T01:30 local New York happens twice (clocks
    /// jump from 02:00 EDT back to 01:00 EST).
    func testOverlap() throws {
        let ny = try zone("America/New_York")
        // 2024-11-03T01:30 local as a naive count = 1730597400.
        let r = ny.resolve(1730597400)
        guard case .overlap(let earlier, let later) = r else {
            return XCTFail("expected an overlap, got \(r)")
        }
        XCTAssertLessThan(earlier, later)
        // The two instants are one hour apart (the DST hour).
        XCTAssertEqual(later - earlier, 3600)
        // compatible picks the earlier, later picks the later.
        XCTAssertEqual(try ny.localToUTC(1730597400, choice: .compatible), earlier)
        XCTAssertEqual(try ny.localToUTC(1730597400, choice: .later), later)
        // reject throws.
        XCTAssertThrowsError(try ny.localToUTC(1730597400, choice: .reject))
    }

    /// Round-trip: for instants away from transitions, localToUTC(localTime)
    /// returns the original instant.
    func testRoundTrip() throws {
        let berlin = try zone("Europe/Berlin")
        // A spread of instants across years and offsets.
        for utc in stride(from: Int64(-86400 * 365), to: Int64(86400 * 365 * 50), by: 86400 * 37) {
            let lt = berlin.localTime(at: utc)
            let local = utc + Int64(lt.offset)
            // Away from transitions this must round-trip; near a transition
            // it may be a gap or overlap, which is fine.
            if case .instant(let back) = berlin.resolve(local) {
                XCTAssertEqual(back, utc, "round-trip failed at \(utc)")
            }
        }
    }

    /// A zone with no DST: every local time maps to a unique instant.
    func testNoDSTZone() throws {
        let reykjavik = try zone("Atlantic/Reykjavik")
        // 2024-07-15T12:00 local (GMT/+0 year-round) = 12:00 UTC.
        let r = reykjavik.resolve(1721044800)
        guard case .instant(let utc) = r else {
            return XCTFail("expected an instant, got \(r)")
        }
        XCTAssertEqual(utc, 1721044800)
    }
}