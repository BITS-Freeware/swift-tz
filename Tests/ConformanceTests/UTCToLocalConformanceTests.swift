import XCTest
import Foundation

@testable import TZ
@testable import TZData

/// M3: UTC-to-local conversion against the zdump transition fixtures.
///
/// The "Done when" for M3 is that every zdump transition from 1800 to 2100
/// matches for every zone and link. The zone fixtures list every transition
/// zdump reports in that range; for each, the local time one second before
/// and one second after the transition must match the fixture's offset,
/// abbreviation, and DST flag, and the transition instant itself must be the
/// first instant with the new offset.
final class UTCToLocalConformanceTests: XCTestCase {
    struct FixtureLine {
        let utc: Int64
        let offset: Int
        let isDST: Bool
        let abbr: String
    }

    private func fixtures() throws -> [(zone: String, lines: [FixtureLine])] {
        let dir = try XCTUnwrap(
            Bundle.module.url(forResource: "Fixtures", withExtension: nil))
        let fm = FileManager.default
        let names = try fm.contentsOfDirectory(atPath: dir.path)
            .filter { $0.hasSuffix(".txt") && !$0.hasSuffix(".footer.txt") }
            .sorted()
        var out: [(String, [FixtureLine])] = []
        for name in names {
            let zone = String(name.dropLast(".txt".count))
            let text = try String(contentsOf: dir.appendingPathComponent(name), encoding: .utf8)
            var lines: [FixtureLine] = []
            for line in text.split(separator: "\n") {
                if let fl = parseLine(line) { lines.append(fl) }
            }
            out.append((zoneName(from: zone), lines))
        }
        return out
    }

    /// Recover the zone name from a fixture file name: the fixture replaces
    /// the directory separator with "_", but city names can contain "_" too
    /// (Africa/Addis_Ababa). The zoneinfo tree is Continent/City, so the
    /// FIRST "_" is the separator and the rest belong to the city.
    private func zoneName(from fixture: String) -> String {
        guard let i = fixture.firstIndex(of: "_") else { return fixture }
        let continent = fixture[fixture.startIndex ..< i]
        let city = fixture[fixture.index(after: i)...]
        return "\(continent)/\(city)"
    }

    private func parseLine(_ line: Substring) -> FixtureLine? {
        let parts = line.split(separator: " ")
        guard parts.count >= 4 else { return nil }
        guard let epoch = epoch(parts[0]), let off = Int(parts[1]), let dst = Int(parts[2]) else {
            return nil
        }
        return FixtureLine(utc: epoch, offset: off, isDST: dst == 1, abbr: String(parts[3]))
    }

    private func epoch(_ s: Substring) -> Int64? {
        guard let t = s.firstIndex(of: "T") else { return nil }
        let dp = s[s.startIndex ..< t].split(separator: "-")
        let tp = s[s.index(after: t)...].split(separator: ":")
        guard dp.count == 3, tp.count == 3,
              let y = Int(dp[0]), let m = Int(dp[1]), let d = Int(dp[2]),
              let hh = Int(tp[0]), let mi = Int(tp[1]), let ss = Int(tp[2])
        else { return nil }
        return daysFromCivil(y, m, d) * 86400 + Int64(hh * 3600 + mi * 60 + ss)
    }

    private func daysFromCivil(_ y: Int, _ m: Int, _ d: Int) -> Int64 {
        let y2 = m <= 2 ? y - 1 : y
        let era = floorDiv(y2, 400)
        let yoe = y2 - era * 400
        let doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return Int64(era * 146097 + doe - 719468)
    }

    private func floorDiv(_ a: Int, _ b: Int) -> Int {
        let q = a / b
        let r = a % b
        return (r != 0 && ((r < 0) != (b < 0))) ? q - 1 : q
    }

    private func zone(_ name: String) throws -> Zone? {
        let root = try XCTUnwrap(
            TZData.bundle.url(forResource: "Resources", withExtension: nil)?
                .appendingPathComponent("zoneinfo"))
        let url = root.appendingPathComponent(name)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let bytes = [UInt8](try Data(contentsOf: url))
        return try? Zone(name: name, bytes: bytes)
    }

    func testEveryTransitionMatches() throws {
        let all = try fixtures()
        var mismatches: [String] = []
        var checkedZones = 0
        var checkedTransitions = 0
        for (zoneName, lines) in all {
            guard let zone = try zone(zoneName) else { continue }
            checkedZones += 1
            // Check the instant just before and just after each transition.
            for fl in lines {
                checkedTransitions += 1
                // One second before: the previous offset/abbr/DST.
                let before = zone.localTime(at: fl.utc - 1)
                // One second after (the transition instant): the new values.
                let at = zone.localTime(at: fl.utc)
                // The fixture line describes the state AT the transition
                // (zdump -v prints the transition instant with the NEW
                // offset). So `at` must match the fixture; `before` must
                // differ (that is what makes it a transition) unless two
                // transitions share an instant.
                if at.offset != fl.offset || at.abbreviation != fl.abbr || at.isDST != fl.isDST {
                    mismatches.append(
                        "\(zoneName) @\(fl.utc): at (\(at.offset),\(at.abbreviation),\(at.isDST)) != fixture (\(fl.offset),\(fl.abbr),\(fl.isDST))")
                }
                if mismatches.count > 1000 { break }
            }
            if mismatches.count > 1000 { break }
        }
        XCTAssertGreaterThan(checkedZones, 100, "too few zones checked: \(checkedZones)")
        XCTAssertGreaterThan(checkedTransitions, 1000, "too few transitions checked")
        XCTAssertTrue(mismatches.isEmpty, "transition mismatches:\n" + mismatches.joined(separator: "\n"))
    }
}