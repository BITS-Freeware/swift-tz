import XCTest

@testable import TZ
@testable import TZData

/// M3/M7: UTC-to-local conversion against the zdump transition fixtures,
/// held entry by entry.
///
/// The fixtures under `Tests/ConformanceTests/Fixtures/` are one file per
/// zone (`Continent_City.txt`, the zone path with every "/" replaced by "_"):
/// every transition `zdump -v -c 1800,2100` reports in that range, each line
/// `<YYYY>-<MM>-<DD>T<hh>:<mm>:<ss> <gmtoff> <isdst> <ABBR>`.
///
/// M7's gate: the test fails if ANY fixture zone does not load or does not
/// match — no zone is silently skipped. The comparison is entry by entry
/// over the whole transition list (`Zone.transitions(inRange:)`), not just
/// the instants the fixture happens to name, and the fixture's zone set must
/// be exactly the compiled zone set.
final class UTCToLocalConformanceTests: XCTestCase {
    struct FixtureLine: Equatable {
        let utc: Int64
        let offset: Int
        let isDST: Bool
        let abbr: String
    }

    private static let from1800: Int64 = -5364662400  // 1800-01-01T00:00:00Z
    private static let to2100: Int64 = 4102444800  // 2100-01-01T00:00:00Z

    // MARK: - Fixture loading

    /// The fixture files for the 1800–2100 pass, as (zone name, lines).
    private func zoneFixtures() throws -> [(zone: String, lines: [FixtureLine])] {
        let dir = try XCTUnwrap(
            Bundle.module.url(forResource: "Fixtures", withExtension: nil))
        let fm = FileManager.default
        let names = try fm.contentsOfDirectory(atPath: dir.path)
            .filter { $0.hasSuffix(".txt") && !$0.hasSuffix(".footer.txt") }
            .sorted()
        XCTAssertFalse(names.isEmpty, "no zone fixtures found")
        var out: [(String, [FixtureLine])] = []
        for name in names {
            let base = String(name.dropLast(".txt".count))
            // M7: a fixture whose zone does not exist in the compiled tree is
            // a failure, not a silent skip.
            guard let zone = FixtureResolution.zone(forFixtureBase: base) else {
                XCTFail("fixture \(name) has no matching compiled zone")
                continue
            }
            let text = try String(contentsOf: dir.appendingPathComponent(name), encoding: .utf8)
            var lines: [FixtureLine] = []
            for line in text.split(separator: "\n") {
                if let fl = FixtureLine(line) { lines.append(fl) }
            }
            out.append((zone, lines))
        }
        return out
    }

    private func loadZone(_ name: String) throws -> Zone {
        let root = try XCTUnwrap(
            TZData.bundle.url(forResource: "Resources", withExtension: nil)?
                .appendingPathComponent("zoneinfo"))
        let url = root.appendingPathComponent(name)
        let bytes = [UInt8](try Data(contentsOf: url))
        return try Zone(name: name, bytes: bytes)
    }

    // MARK: - The entry-by-entry comparison

    /// Every fixture zone loads and its full transition list (table + footer)
    /// matches the fixture entry by entry. Fails on the first zone that does
    /// not load or does not match.
    func testEveryTransitionMatches() throws {
        let fixtures = try zoneFixtures()
        var mismatches: [String] = []
        var checkedZones = 0
        var checkedTransitions = 0

        for (zoneName, lines) in fixtures {
            // M7: a zone that does not load is a failure, not a skip.
            let zone: Zone
            do {
                zone = try loadZone(zoneName)
            } catch {
                XCTFail("zone \(zoneName) failed to load: \(error)")
                continue
            }
            checkedZones += 1

            // The fixture's transitions, as the list zdump reports them.
            // zdump -v prints two lines per transition: the last instant of
            // the OLD state, and the transition instant with the NEW state.
            // So the fixture is a sequence of state-change boundaries. Build
            // the same sequence from the zone: for each transition, the
            // instant before (old state) and the transition instant (new
            // state).
            let want = lines
            // Anchor the comparison to the fixture's own first line: the
            // fixture records the transitions zdump could render, and zdump
            // drops the ones whose year field overflows (before 1901). The
            // fixture's first line is the instant just before its first
            // transition, so the zone's first comparable transition is one
            // second after it. This keeps the two lists aligned entry by
            // entry without guessing zdump's rendering limits.
            let start: Int64
            if let first = lines.first {
                start = first.utc - 1
            } else {
                start = Self.from1800
            }
            let got = Self.boundaryList(
                zone: zone, from: start, to: Self.to2100)

            if got != want {
                let diff = Self.firstDifference(got, want)
                mismatches.append("\(zoneName): \(diff)")
                if mismatches.count > 20 { break }
            }
            checkedTransitions += want.count
        }

        // M7: the fixture's zone set is exactly the compiled zone set.
        let fixtureZones = Set(fixtures.map { $0.zone })
        let compiled = try FixtureResolution.compiledZoneNames()
        let missing = compiled.subtracting(fixtureZones)
        let extra = fixtureZones.subtracting(compiled)
        XCTAssertTrue(missing.isEmpty, "compiled zones without a fixture: \(missing.sorted().prefix(10))")
        XCTAssertTrue(extra.isEmpty, "fixtures without a compiled zone: \(extra.sorted().prefix(10))")

        XCTAssertGreaterThan(checkedZones, 100, "too few zones checked: \(checkedZones)")
        XCTAssertGreaterThan(checkedTransitions, 1000, "too few transitions checked")
        XCTAssertTrue(mismatches.isEmpty, "transition mismatches:\n" + mismatches.joined(separator: "\n"))
    }

    /// The first entry where the two lists differ, for a readable failure.
    private static func firstDifference(_ got: [FixtureLine], _ want: [FixtureLine]) -> String {
        if got.count != want.count {
            return "count \(got.count) != \(want.count)"
        }
        for (g, w) in zip(got, want) {
            if g != w {
                return "at \(g.utc): got (\(g.offset),\(g.abbr),\(g.isDST)) != fixture (\(w.offset),\(w.abbr),\(w.isDST))"
            }
        }
        return "lists differ"
    }

    /// The state-change boundary list `zdump -v` prints, built from the zone:
    /// for each transition in `[from, to)`, the instant just before (the last
    /// instant of the old state) and the transition instant (the first instant
    /// of the new state). This is the sequence the fixture records, so the
    /// comparison is entry by entry against the whole list.
    private static func boundaryList(zone: Zone, from: Int64, to: Int64) -> [FixtureLine] {
        var out: [FixtureLine] = []
        let transitions = zone.transitions(inRange: from, to: to)
        for t in transitions {
            // The instant just before the transition: the old state.
            let before = zone.localTime(at: t.utc - 1)
            out.append(
                FixtureLine(utc: t.utc - 1, offset: before.offset, isDST: before.isDST, abbr: before.abbreviation))
            // The transition instant: the new state.
            out.append(
                FixtureLine(utc: t.utc, offset: t.offset, isDST: t.isDST, abbr: t.abbreviation))
        }
        return out
    }
}

// MARK: - Fixture line parsing

extension UTCToLocalConformanceTests.FixtureLine {
    init?(_ line: Substring) {
        let parts = line.split(separator: " ")
        guard parts.count >= 4 else { return nil }
        guard let epoch = UTCToLocalConformanceTests.FixtureLine.epoch(parts[0]) else { return nil }
        guard let off = Int(parts[1]), let dst = Int(parts[2]) else { return nil }
        self.utc = epoch
        self.offset = off
        self.isDST = dst == 1
        self.abbr = String(parts[3])
    }

    /// Parse "YYYY-MM-DDThh:mm:ss" into a Unix epoch (proleptic Gregorian).
    static func epoch(_ s: Substring) -> Int64? {
        guard let t = s.firstIndex(of: "T") else { return nil }
        let datePart = s[s.startIndex ..< t]
        let timePart = s[s.index(after: t)...]
        let dp = datePart.split(separator: "-")
        let tp = timePart.split(separator: ":")
        guard dp.count == 3, tp.count == 3,
              let y = Int(dp[0]), let m = Int(dp[1]), let d = Int(dp[2]),
              let hh = Int(tp[0]), let mi = Int(tp[1]), let ss = Int(tp[2])
        else { return nil }
        return daysFromCivil(y, m, d) * 86400 + Int64(hh * 3600 + mi * 60 + ss)
    }

    static func daysFromCivil(_ y: Int, _ m: Int, _ d: Int) -> Int64 {
        let y2 = m <= 2 ? y - 1 : y
        let era = floorDiv(y2, 400)
        let yoe = y2 - era * 400
        let doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return Int64(era * 146097 + doe - 719468)
    }

    static func floorDiv(_ a: Int, _ b: Int) -> Int {
        let q = a / b
        let r = a % b
        return (r != 0 && ((r < 0) != (b < 0))) ? q - 1 : q
    }
}