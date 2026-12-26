import XCTest

@testable import TZ
@testable import TZData

/// M5: lookup time grows no more than logarithmically in the transition
/// count (ROADMAP.md M5: "shown by a test").
///
/// The test builds synthetic zones with 2^k transitions for k in a range and
/// checks that the time to find the offset at a random instant grows like
/// log2(n): doubling the transition count adds a constant to the work, not a
/// multiple. It measures the binary search directly (Zone.upperBound is the
/// search) plus a full localTime call, and asserts the growth is bounded.
final class LookupGrowthTests: XCTestCase {
    /// Build a synthetic version 2 TZif file with `n` transitions at evenly
    /// spaced instants, alternating two local time types.
    private func syntheticZone(transitions n: Int) throws -> Zone {
        func u32(_ v: Int) -> [UInt8] {
            [UInt8((UInt32(v) >> 24) & 0xFF), UInt8((UInt32(v) >> 16) & 0xFF),
             UInt8((UInt32(v) >> 8) & 0xFF), UInt8(UInt32(v) & 0xFF)]
        }
        func u64(_ v: Int64) -> [UInt8] {
            var out = u32(Int((UInt64(v) >> 32) & 0xFFFFFFFF))
            out += u32(Int(UInt64(v) & 0xFFFFFFFF))
            return out
        }
        // Designations: "AAAA\0BBBB\0" is 10 octets (4+1+4+1).
        let designations: [UInt8] = Array("AAAA\0BBBB\0".utf8)
        let charcnt = designations.count
        var b: [UInt8] = []
        // A data block: timecnt transitions (timeSize each), timecnt type
        // indices, typecnt type records (6 bytes), designations, leapcnt
        // records, isstdcnt, isutcnt.
        func dataBlock(timecnt: Int, timeSize: Int) -> [UInt8] {
            var d: [UInt8] = []
            // Transition times, ascending, one day apart from 1970-01-02.
            for i in 0 ..< timecnt {
                let t = Int64(i + 1) * 86400
                d += timeSize == 4 ? u32(Int(t)) : u64(t)
            }
            // Transition types, alternating 0 and 1.
            for i in 0 ..< timecnt {
                d.append(UInt8(i % 2))
            }
            // Two type records: utoff 0, isdst 0/1, desigidx 0/4.
            d += u32(0); d.append(0x00); d.append(0x00)  // AAAA
            d += u32(0); d.append(0x01); d.append(0x04)  // BBBB
            d += designations
            return d
        }
        // Version 1 header: timecnt 0, typecnt 2, charcnt 8.
        b += [0x54, 0x5A, 0x69, 0x66]  // magic
        b.append(0x32)  // version '2'
        b += repeatElement(0x00, count: 15)
        b += u32(0)  // isutcnt
        b += u32(0)  // isstdcnt
        b += u32(0)  // leapcnt
        b += u32(0)  // timecnt
        b += u32(2)  // typecnt
        b += u32(charcnt)  // charcnt
        b += dataBlock(timecnt: 0, timeSize: 4)
        // Version 2 header: timecnt n, typecnt 2, charcnt 8.
        b += [0x54, 0x5A, 0x69, 0x66]
        b.append(0x32)
        b += repeatElement(0x00, count: 15)
        b += u32(0)  // isutcnt
        b += u32(0)  // isstdcnt
        b += u32(0)  // leapcnt
        b += u32(n)  // timecnt
        b += u32(2)  // typecnt
        b += u32(charcnt)  // charcnt
        b += dataBlock(timecnt: n, timeSize: 8)
        // Footer: NL + empty TZ string + NL.
        b.append(0x0A)
        b.append(0x0A)
        return try Zone(name: "synthetic", bytes: b)
    }

    /// Time the binary search over n transitions, averaged over samples.
    private func searchTime(n: Int, samples: Int = 200) -> Double {
        let zone = try! syntheticZone(transitions: n)
        let times = zone.transitionTimes
        var total = 0.0
        for s in 0 ..< samples {
            let target = Int64((s * 7919) % max(n, 1)) * 86400
            let start = ContinuousClock.now
            _ = Zone.upperBound(times, target)
            let elapsed = ContinuousClock.now - start
            total += Double(elapsed.components.attoseconds) / 1e18
        }
        return total / Double(samples)
    }

    func testLookupGrowsLogarithmically() throws {
        // n = 1024, 4096, 16384, 65536: each doubling should add a small
        // constant to the search time, not multiply it. A linear search would
        // double the time per doubling; a logarithmic one adds a little.
        let sizes = [1024, 4096, 16384, 65536]
        var times: [Double] = []
        for n in sizes {
            times.append(searchTime(n: n))
        }
        // The ratio of the largest to the smallest search time must be far
        // below the ratio of the sizes (64x) — a logarithmic search over 64x
        // more data is only ~6 steps slower, a small constant factor.
        let sizeRatio = Double(sizes.last!) / Double(sizes.first!)
        let timeRatio = times.last! / max(times.first!, 1e-9)
        XCTAssertLessThan(
            timeRatio, sizeRatio / 4.0,
            "search time grew \(timeRatio)x for \(sizeRatio)x data (must be sub-linear); times: \(times)")
        // And the absolute growth per doubling is bounded: the time at 65536
        // is at most, say, 16x the time at 1024 (log2(64) = 6 steps).
        XCTAssertLessThan(timeRatio, 16.0, "search time grew too fast: \(times)")
    }

    func testFullLocalTimeGrowsLogarithmically() throws {
        // The same bound on the full localTime call (search + type lookup).
        let sizes = [1024, 16384, 65536]
        var times: [Double] = []
        for n in sizes {
            let zone = try syntheticZone(transitions: n)
            var total = 0.0
            for s in 0 ..< 100 {
                let target = Int64((s * 7919) % max(n, 1)) * 86400
                let start = ContinuousClock.now
                _ = zone.localTime(at: target)
                let elapsed = ContinuousClock.now - start
                total += Double(elapsed.components.attoseconds) / 1e18
            }
            times.append(total / 100)
        }
        let sizeRatio = Double(sizes.last!) / Double(sizes.first!)
        let timeRatio = times.last! / max(times.first!, 1e-9)
        XCTAssertLessThan(
            timeRatio, sizeRatio / 4.0,
            "localTime grew \(timeRatio)x for \(sizeRatio)x data; times: \(times)")
    }
}