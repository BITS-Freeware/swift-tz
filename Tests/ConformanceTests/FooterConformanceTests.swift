import XCTest

@testable import TZ
@testable import TZData

/// M7: the footer pass to 2500, held entry by entry.
///
/// The fixtures under `Tests/ConformanceTests/Fixtures/` are one file per
/// zone (`Continent_City.footer.txt`, the zone path with every "/" replaced
/// by "_"): every transition `zdump -v -c 2100,2500` reports in that range,
/// each line `<YYYY>-<MM>-<DD>T<hh>:<mm>:<ss> <gmtoff> <isdst> <ABBR>`. A
/// zone whose TZ string has no future rules (or whose file has no footer)
/// gets an empty fixture.
///
/// M7's gate: the test fails if ANY fixture zone does not load or does not
/// match — no zone is silently skipped. The comparison is entry by entry
/// over the whole transition list (`Zone.transitions(inRange:)`), not just
/// the instants the fixture happens to name, and the fixture's zone set must
/// be exactly the compiled zone set.
final class FooterConformanceTests: XCTestCase {
    private static let from2100: Int64 = 4102444800  // 2100-01-01T00:00:00Z
    private static let to2500: Int64 = 16725225600  // 2500-01-01T00:00:00Z (zdump's upper bound)

    private func footerFixtures() throws -> [(zone: String, lines: [UTCToLocalConformanceTests.FixtureLine])] {
        let dir = try XCTUnwrap(
            Bundle.module.url(forResource: "Fixtures", withExtension: nil))
        let fm = FileManager.default
        let names = try fm.contentsOfDirectory(atPath: dir.path)
            .filter { $0.hasSuffix(".footer.txt") }
            .sorted()
        XCTAssertFalse(names.isEmpty, "no footer fixtures found")
        var out: [(String, [UTCToLocalConformanceTests.FixtureLine])] = []
        for name in names {
            let base = String(name.dropLast(".footer.txt".count))
            // M7: a fixture whose zone does not exist in the compiled tree is
            // a failure, not a silent skip.
            guard let zone = FixtureResolution.zone(forFixtureBase: base) else {
                XCTFail("footer fixture \(name) has no matching compiled zone")
                continue
            }
            let text = try String(contentsOf: dir.appendingPathComponent(name), encoding: .utf8)
            var lines: [UTCToLocalConformanceTests.FixtureLine] = []
            for line in text.split(separator: "\n") {
                if let fl = UTCToLocalConformanceTests.FixtureLine(line) { lines.append(fl) }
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

    /// Every footer fixture zone loads and its full transition list over
    /// 2100–2500 matches the fixture entry by entry. Fails on the first zone
    /// that does not load or does not match.
    func testFooterTransitionsMatchForEveryZone() throws {
        let fixtures = try footerFixtures()
        var mismatches: [String] = []
        var checkedZones = 0
        var checkedTransitions = 0

        for (zone, lines) in fixtures {
            // M7: a zone that does not load is a failure, not a skip.
            let z: Zone
            do {
                z = try loadZone(zone)
            } catch {
                XCTFail("zone \(zone) failed to load: \(error)")
                continue
            }
            checkedZones += 1

            let want = lines
            // Anchor to the fixture's own first line (the instant just before
            // its first transition), so the zone's list lines up entry by
            // entry with the fixture's without guessing zdump's limits.
            let start: Int64
            if let first = lines.first {
                start = first.utc - 1
            } else {
                start = Self.from2100
            }
            // The footer fixture uses the same two-line-per-transition boundary
            // convention as the zone fixture: the instant just before (old
            // state) and the transition instant (new state). Build the same
            // boundary list from the zone.
            let got = Self.boundaryList(zone: z, from: start, to: Self.to2500)

            if got != want {
                let diff = Self.firstDifference(got, want)
                mismatches.append("\(zone): \(diff)")
                if mismatches.count > 20 { break }
            }
            checkedTransitions += want.count
        }

        // M7: the fixture's zone set is exactly the compiled zone set.
        let fixtureZones = Set(fixtures.map { $0.zone })
        let compiled = try FixtureResolution.compiledZoneNames()
        let missing = compiled.subtracting(fixtureZones)
        let extra = fixtureZones.subtracting(compiled)
        XCTAssertTrue(missing.isEmpty, "compiled zones without a footer fixture: \(missing.sorted().prefix(10))")
        XCTAssertTrue(extra.isEmpty, "footer fixtures without a compiled zone: \(extra.sorted().prefix(10))")

        XCTAssertGreaterThan(checkedZones, 100, "too few zones checked: \(checkedZones)")
        XCTAssertGreaterThan(checkedTransitions, 1000, "too few transitions checked")
        XCTAssertTrue(mismatches.isEmpty, "footer mismatches:\n" + mismatches.joined(separator: "\n"))
    }

    private static func firstDifference(
        _ got: [UTCToLocalConformanceTests.FixtureLine],
        _ want: [UTCToLocalConformanceTests.FixtureLine]
    ) -> String {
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

    /// The state-change boundary list `zdump -v` prints: for each transition in
    /// `[from, to)`, the instant just before (old state) and the transition
    /// instant (new state).
    private static func boundaryList(
        zone: Zone, from: Int64, to: Int64
    ) -> [UTCToLocalConformanceTests.FixtureLine] {
        var out: [UTCToLocalConformanceTests.FixtureLine] = []
        let transitions = zone.transitions(inRange: from, to: to)
        for t in transitions {
            let before = zone.localTime(at: t.utc - 1)
            out.append(
                UTCToLocalConformanceTests.FixtureLine(
                    utc: t.utc - 1, offset: before.offset, isDST: before.isDST, abbr: before.abbreviation))
            out.append(
                UTCToLocalConformanceTests.FixtureLine(
                    utc: t.utc, offset: t.offset, isDST: t.isDST, abbr: t.abbreviation))
        }
        return out
    }
}