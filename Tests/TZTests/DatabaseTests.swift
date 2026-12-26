import XCTest

@testable import TZ
@testable import TZData

/// M3: the database as a value — zone names, links, zone1970.tab metadata,
/// and loading from TZData or a directory.
final class DatabaseTests: XCTestCase {
    func testLoadBundledDatabase() throws {
        let db = try Database.load()
        XCTAssertGreaterThan(db.names.count, 500, "too few zones: \(db.names.count)")
        XCTAssertTrue(db.names.contains("Europe/Berlin"))
        XCTAssertTrue(db.names.contains("America/New_York"))
    }

    func testResolveAZone() throws {
        let db = try Database.load()
        let z = try XCTUnwrap(db.zone(named: "Europe/Berlin"))
        XCTAssertEqual(z.name, "Europe/Berlin")
        // A known instant: 2024-07-15T12:00:00Z is CEST (+2) in Berlin.
        let lt = z.localTime(at: 1721044800)
        XCTAssertEqual(lt.offset, 7200)
        XCTAssertEqual(lt.abbreviation, "CEST")
        XCTAssertTrue(lt.isDST)
    }

    func testResolveALink() throws {
        let db = try Database.load()
        // The compiled data dereferences links into full zone files (zic's
        // default), so US/Eastern is a real zone here, equal to
        // America/New_York. A system zoneinfo directory may instead hold
        // name-only links, which load(directory:) resolves.
        let z = try XCTUnwrap(db.zone(named: "US/Eastern"))
        let ny = try XCTUnwrap(db.zone(named: "America/New_York"))
        let ltLink = z.localTime(at: 1721044800)
        let ltTarget = ny.localTime(at: 1721044800)
        XCTAssertEqual(ltLink.offset, ltTarget.offset)
        XCTAssertEqual(ltLink.abbreviation, ltTarget.abbreviation)
    }

    func testZone1970Metadata() throws {
        let db = try Database.load()
        XCTAssertFalse(db.zone1970.isEmpty, "zone1970.tab metadata missing")
        // Every entry has at least one country, coordinates, and a name.
        for e in db.zone1970.prefix(50) {
            XCTAssertFalse(e.countries.isEmpty)
            XCTAssertFalse(e.coordinates.isEmpty)
            XCTAssertFalse(e.name.isEmpty)
        }
        // Germany's entry points at Europe/Berlin? zone1970.tab lists by
        // country; DE -> Europe/Berlin is not guaranteed, but the metadata
        // must parse. Check a known one: the first entry's name resolves.
        if let first = db.zone1970.first {
            XCTAssertNotNil(db.zone(named: first.name) ?? db.link(named: first.name))
        }
    }

    func testLoadFromDirectory() throws {
        let root = try XCTUnwrap(
            TZData.bundle.url(forResource: "Resources", withExtension: nil)?
                .appendingPathComponent("zoneinfo"))
        let db = try Database.load(directory: root)
        XCTAssertGreaterThan(db.names.count, 500)
        XCTAssertTrue(db.names.contains("Europe/Berlin"))
    }

    func testUnknownNameIsNil() throws {
        let db = try Database.load()
        XCTAssertNil(db.zone(named: "Nowhere/Specific"))
    }
}