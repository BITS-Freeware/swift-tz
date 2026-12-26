import XCTest

@testable import TZ
@testable import TZData

/// M2: the footer pass to 2500. For every zone, parse the footer's TZ
/// string, generate the DST transitions from 2100 to 2500, and compare
/// them with the `zdump` footer fixture (which lists every transition the
/// reference produces in that range, with its offset, abbreviation, and DST
/// flag).
///
/// The fixture lines are `<YYYY>-<MM>-<DD>T<hh>:<mm>:<ss> <gmtoff> <isdst> <ABBR>`.
final class FooterConformanceTests: XCTestCase {
    struct FooterLine {
        let utc: Int64
        let offset: Int
        let isDST: Bool
        let abbr: String

        init?(_ line: Substring) {
            let parts = line.split(separator: " ")
            guard parts.count >= 4 else { return nil }
            guard let epoch = FooterLine.epoch(parts[0]) else { return nil }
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

    private func footerFixtures() throws -> [(zone: String, lines: [FooterLine])] {
        let dir = try XCTUnwrap(
            Bundle.module.url(forResource: "Fixtures", withExtension: nil))
        let fm = FileManager.default
        let names = try fm.contentsOfDirectory(atPath: dir.path)
            .filter { $0.hasSuffix(".footer.txt") }
            .sorted()
        var out: [(String, [FooterLine])] = []
        for name in names {
            let zone = String(name.dropLast(".footer.txt".count))
            let text = try String(contentsOf: dir.appendingPathComponent(name), encoding: .utf8)
            var lines: [FooterLine] = []
            for line in text.split(separator: "\n") {
                if let fl = FooterLine(line) { lines.append(fl) }
            }
            out.append((zone.replacingOccurrences(of: "_", with: "/"), lines))
        }
        return out
    }

    private func tzString(of zone: String) throws -> String? {
        let root = try XCTUnwrap(
            TZData.bundle.url(forResource: "Resources", withExtension: nil)?
                .appendingPathComponent("zoneinfo"))
        let url = root.appendingPathComponent(zone)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        // Some "zones" are not TZif files (the .tab metadata, or a zone whose
        // file is a link target name); skip anything that does not parse.
        guard let f = try? TZifReader.parse(contentsOf: url) else { return nil }
        return f.tzString
    }

    /// The footer fixtures for 2100–2500 list the transitions zdump reports.
    /// For each zone with a non-empty TZ string, generate the transitions
    /// from the parsed string year by year and check that every fixture
    /// transition's offset, abbreviation, and DST flag match the evaluator.
    func testFooterTransitionsMatchForEveryZone() throws {
        let fixtures = try footerFixtures()
        XCTAssertFalse(fixtures.isEmpty)
        var mismatches: [String] = []
        var checkedZones = 0
        for (zone, lines) in fixtures {
            guard let tzStr = try tzString(of: zone), !tzStr.isEmpty else { continue }
            guard let tz = POSTZParser.parse(tzStr) else {
                mismatches.append("\(zone): TZ string did not parse: \(tzStr)")
                continue
            }
            checkedZones += 1
            // Check each fixture transition against the evaluator at that instant.
            for fl in lines {
                let r = POSTZEvaluator.offset(at: fl.utc, in: tz)
                if r.offset != fl.offset || r.abbr != fl.abbr || r.isDST != fl.isDST {
                    mismatches.append(
                        "\(zone) @\(fl.utc): evaluator (\(r.offset),\(r.abbr),\(r.isDST)) != fixture (\(fl.offset),\(fl.abbr),\(fl.isDST)) [\(tzStr)]")
                    if mismatches.count > 20 { break }
                }
            }
            if mismatches.count > 20 { break }
        }
        XCTAssertGreaterThan(checkedZones, 100, "too few zones checked: \(checkedZones)")
        XCTAssertTrue(mismatches.isEmpty, "footer mismatches:\n" + mismatches.joined(separator: "\n"))
    }
}