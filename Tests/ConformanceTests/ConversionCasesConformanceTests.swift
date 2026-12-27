import XCTest

@testable import TZ
@testable import TZData

/// M7 gate 3: the generated local-to-UTC conversion cases.
///
/// `scripts/make-conversion-cases.py` derives, from the zdump fixtures ONLY
/// (never from this library), a case for every transition in the 1800–2100
/// fixture: one second and one hour on each side of the transition, one in
/// the middle of each gap, and one in the middle of each overlap, with the
/// answer for each of `compatible`, `earlier`, `later`, and `reject`. The
/// cases are committed under `ConversionCases/`, one file per zone.
///
/// This test checks every case against the library. A case line is:
///
///   <local> <compatible> <earlier> <later> <reject>
///
/// where `-` means that choice throws. The rule (RFC 9557 and Temporal):
/// `compatible` takes the later instant in a gap and the earlier in an
/// overlap; `earlier` and `later` pick one side; `reject` throws on a gap or
/// overlap.
final class ConversionCasesConformanceTests: XCTestCase {
    private func zone(_ name: String) throws -> Zone {
        let root = try XCTUnwrap(
            TZData.bundle.url(forResource: "Resources", withExtension: nil)?
                .appendingPathComponent("zoneinfo"))
        let url = root.appendingPathComponent(name)
        let bytes = [UInt8](try Data(contentsOf: url))
        return try Zone(name: name, bytes: bytes)
    }

    /// The zone paths under ConversionCases/, sorted.
    private func caseZones() throws -> [String] {
        let dir = try XCTUnwrap(
            Bundle.module.url(forResource: "ConversionCases", withExtension: nil))
        let fm = FileManager.default
        let names = try fm.contentsOfDirectory(atPath: dir.path)
            .filter { $0.hasSuffix(".cases") }
            .sorted()
        XCTAssertFalse(names.isEmpty, "no conversion case files found")
        // The case file name is the zone path with every "/" replaced by "_".
        // Resolve each back to the compiled zone.
        return names.map { FixtureResolution.zone(forFixtureBase: String($0.dropLast(".cases".count))) ?? String($0.dropLast(".cases".count)) }
    }

    /// Every generated case matches the library's answer for all four
    /// choices. Fails on the first mismatch.
    func testEveryConversionCase() throws {
        let zones = try caseZones()
        XCTAssertGreaterThanOrEqual(zones.count, 500, "too few case zones: \(zones.count)")
        var checked = 0
        var mismatches: [String] = []
        var resolved = 0
        for zone in zones {
            // The case file is named by the fixture base (zone with "/" -> "_").
            let base = zone.replacingOccurrences(of: "/", with: "_")
            let dir = try XCTUnwrap(
                Bundle.module.url(forResource: "ConversionCases", withExtension: nil))
            let url = dir.appendingPathComponent(base + ".cases")
            guard let text = try? String(contentsOf: url, encoding: .utf8) else {
                XCTFail("no case file for \(zone) (\(base).cases)")
                continue
            }
            let z: Zone
            do {
                z = try self.zone(zone)
            } catch {
                XCTFail("zone \(zone) failed to load: \(error)")
                continue
            }
            resolved += 1
            for line in text.split(separator: "\n") {
                let parts = line.split(separator: " ")
                guard parts.count == 5 else { continue }
                guard let local = Int64(parts[0]) else { continue }
                let comp = parseInstant(parts[1])
                let ear = parseInstant(parts[2])
                let lat = parseInstant(parts[3])
                let rej = parseInstant(parts[4])
                // Check each choice.
                check(choice: .compatible, expected: comp, zone: zone, local: local, mismatches: &mismatches, checked: &checked) { try z.localToUTC(local, choice: .compatible) }
                check(choice: .earlier, expected: ear, zone: zone, local: local, mismatches: &mismatches, checked: &checked) { try z.localToUTC(local, choice: .earlier) }
                check(choice: .later, expected: lat, zone: zone, local: local, mismatches: &mismatches, checked: &checked) { try z.localToUTC(local, choice: .later) }
                check(choice: .reject, expected: rej, zone: zone, local: local, mismatches: &mismatches, checked: &checked) { try z.localToUTC(local, choice: .reject) }
                if mismatches.count > 50 { break }
            }
            if mismatches.count > 50 { break }
        }
        XCTAssertGreaterThan(resolved, 500, "too few zones resolved: \(resolved)")
        XCTAssertGreaterThan(checked, 100_000, "too few cases checked: \(checked)")
        XCTAssertTrue(mismatches.isEmpty, "conversion mismatches:\n" + mismatches.joined(separator: "\n"))
    }

    private func parseInstant(_ s: Substring) -> Int64? {
        s == "-" ? nil : Int64(s)
    }

    private func check(
        choice: Disambiguation,
        expected: Int64?,
        zone: String,
        local: Int64,
        mismatches: inout [String],
        checked: inout Int,
        body: () throws -> Int64
    ) {
        checked += 1
        do {
            let got = try body()
            if let expected, got == expected {
                return
            }
            if expected == nil {
                mismatches.append("\(zone) local \(local) \(choice): expected throw, got \(got)")
            } else {
                mismatches.append("\(zone) local \(local) \(choice): expected \(expected!), got \(got)")
            }
        } catch {
            if expected == nil {
                return  // threw as expected
            }
            mismatches.append("\(zone) local \(local) \(choice): expected \(expected!), threw \(error)")
        }
    }
}