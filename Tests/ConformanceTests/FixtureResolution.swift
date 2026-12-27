import Foundation

@testable import TZData

/// Resolve a fixture file name (the zone path with every "/" replaced by "_",
/// as build-data.sh writes it) back to the compiled zone it stands for, and
/// list the compiled zones.
///
/// The mapping is not reversible from the name alone — a fixture name can
/// stand for a zone with any number of path segments (America/Argentina/
/// Buenos_Aires, America/Indiana/Indianapolis) — so each name is resolved
/// against the compiled zone tree by matching `zone.replacingOccurrences(of:
/// "/", with: "_")`.
enum FixtureResolution {
    /// The compiled zone files (real files, not the .tab metadata), as
    /// (zone path, URL), sorted by path.
    static func compiledZones() throws -> [(name: String, url: URL)] {
        let root = TZData.bundle.url(forResource: "Resources", withExtension: nil)?
            .appendingPathComponent("zoneinfo")
        guard let root else { return [] }
        let fm = FileManager.default
        guard let en = fm.enumerator(at: root, includingPropertiesForKeys: nil) else { return [] }
        var out: [(String, URL)] = []
        for case let url as URL in en {
            let rel = url.path.replacingOccurrences(of: root.path + "/", with: "")
            guard !rel.hasSuffix(".tab") else { continue }
            // Only real zone files: a directory (Africa, America/Argentina,
            // ...) is not a zone and gets no fixture.
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: url.path, isDirectory: &isDir),
                  !isDir.boolValue else { continue }
            out.append((rel, url))
        }
        return out.sorted { $0.0 < $1.0 }
    }

    /// The fixture base name a zone's path maps to: the path with every "/"
    /// replaced by "_".
    static func fixtureBase(for zone: String) -> String {
        zone.replacingOccurrences(of: "/", with: "_")
    }

    /// The compiled zone a fixture base name stands for, or nil when no
    /// compiled zone maps to the name.
    static func zone(forFixtureBase base: String) -> String? {
        let zones = (try? compiledZones()) ?? []
        for (name, _) in zones {
            if fixtureBase(for: name) == base { return name }
        }
        return nil
    }

    /// The set of compiled zone names.
    static func compiledZoneNames() throws -> Set<String> {
        Set(try compiledZones().map { $0.name })
    }
}