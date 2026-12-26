import XCTest

@testable import TZ
@testable import TZData

/// M0 conformance harness: for every compiled zone, check that the data is
/// present and that the zone's fixture exists. Every real conformance case
/// (transitions, POSIX footer, conversion) lands in M1–M4 and is listed in
/// `expected-failures.txt` from the start, so the harness fails on anything
/// it does not name.
final class ConformanceTests: XCTestCase {
    /// Every compiled zone file under the bundled zoneinfo directory.
    func compiledZones() throws -> [String] {
        // `.copy("Resources")` keeps the directory structure: the bundle holds
        // Resources/zoneinfo/... .
        let url = try XCTUnwrap(
            TZData.bundle.url(forResource: "Resources", withExtension: nil)?
                .appendingPathComponent("zoneinfo"),
            "zoneinfo resource missing"
        )
        var zones: [String] = []
        let fm = FileManager.default
        guard let en = fm.enumerator(at: url, includingPropertiesForKeys: nil) else {
            XCTFail("cannot enumerate zoneinfo")
            return []
        }
        for case let file as URL in en {
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: file.path, isDirectory: &isDir), !isDir.boolValue else {
                continue
            }
            let name = file.path
                .replacingOccurrences(of: url.path + "/", with: "")
            if name.hasSuffix(".tab") { continue }
            zones.append(name)
        }
        return zones.sorted()
    }

    /// Every fixture file (one per zone, plus a `.footer.txt` per zone).
    /// The ConformanceTests bundle holds `Fixtures/` directly (`.copy` of the
    /// target's Fixtures directory).
    func fixtureNames() throws -> Set<String> {
        let url = try XCTUnwrap(
            Bundle.module.url(forResource: "Fixtures", withExtension: nil),
            "Fixtures resource missing"
        )
        let fm = FileManager.default
        let names = try fm.contentsOfDirectory(atPath: url.path)
        return Set(names)
    }

    func testEveryZoneHasAFixture() throws {
        let zones = try compiledZones()
        XCTAssertFalse(zones.isEmpty, "no zones compiled")
        let fixtures = try fixtureNames()
        var missing: [String] = []
        for zone in zones {
            let fixture = zone.replacingOccurrences(of: "/", with: "_") + ".txt"
            if !fixtures.contains(fixture) {
                missing.append(zone)
            }
        }
        XCTAssertTrue(missing.isEmpty, "zones without a fixture: \(missing.prefix(20))")
    }

    func testZoneCount() throws {
        let zones = try compiledZones()
        // The 2026f default build has 598 zone files (links included).
        XCTAssertGreaterThan(zones.count, 500, "suspiciously few zones: \(zones.count)")
    }
}