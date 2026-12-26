import Foundation
import TZData

/// The time zone database as a value: the zone names and links it holds,
/// the `zone1970.tab` / `zone.tab` metadata, and loading from `TZData` or
/// from a directory.
///
/// A `Database` is a snapshot: loading reads every zone file once and keeps
/// the parsed zones in memory. `zone(named:)` resolves a name to a `Zone`,
/// following links (a zone file whose first bytes are not "TZif" is a link
/// to the zone it names).
public struct Database: Sendable {
    /// Every zone and link name the database holds, sorted.
    public let names: [String]
    /// The `zone1970.tab` metadata, keyed by zone name. Empty when the
    /// metadata is absent.
    public let zone1970: [Zone1970Entry]

    private let zones: [String: Zone]
    private let links: [String: String]

    init(
        names: [String],
        zones: [String: Zone],
        links: [String: String],
        zone1970: [Zone1970Entry]
    ) {
        self.names = names
        self.zones = zones
        self.links = links
        self.zone1970 = zone1970
    }

    /// The zone a name resolves to, following links. Returns nil when the
    /// name is unknown or a link cannot be resolved.
    public func zone(named name: String) -> Zone? {
        if let z = zones[name] { return z }
        guard let target = links[name] else { return nil }
        return zones[target]
    }

    /// Whether the database holds a link under this name.
    public func link(named name: String) -> String? {
        links[name]
    }

    /// Load the database bundled with `TZData`.
    public static func load() throws -> Database {
        let root = try TZDataRoot.url()
        return try load(directory: root)
    }

    /// Load the database from a directory of zone files (a zoneinfo tree).
    public static func load(directory: URL) throws -> Database {
        let fm = FileManager.default
        var zones: [String: Zone] = [:]
        var links: [String: String] = [:]
        var names: [String] = []

        guard let en = fm.enumerator(at: directory, includingPropertiesForKeys: nil) else {
            throw DatabaseError.cannotEnumerate(directory.path)
        }
        for case let file as URL in en {
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: file.path, isDirectory: &isDir), !isDir.boolValue else {
                continue
            }
            let name = file.path.replacingOccurrences(of: directory.path + "/", with: "")
            if name.hasSuffix(".tab") { continue }
            names.append(name)
            let bytes = [UInt8](try Data(contentsOf: file))
            // A link is a zone file that is not TZif data: its bytes are the
            // name of the zone it points to (zic writes links this way).
            if bytes.count >= 4, bytes[0] == 0x54, bytes[1] == 0x5A, bytes[2] == 0x69, bytes[3] == 0x66 {
                zones[name] = try Zone(name: name, bytes: bytes)
            } else if let target = String(bytes: bytes, encoding: .utf8)?.trimmingCharacters(
                in: .whitespacesAndNewlines
            ), !target.isEmpty {
                links[name] = target
            }
        }
        names.sort()
        let meta = try? loadZone1970(in: directory)
        return Database(names: names, zones: zones, links: links, zone1970: meta ?? [])
    }

    /// Parse `zone1970.tab` in a directory.
    static func loadZone1970(in directory: URL) throws -> [Zone1970Entry] {
        let url = directory.appendingPathComponent("zone1970.tab")
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        var out: [Zone1970Entry] = []
        for line in text.split(separator: "\n") {
            if line.hasPrefix("#") { continue }
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard fields.count >= 3 else { continue }
            // Fields: countries, coordinates, name, [comments].
            let countries = String(fields[0]).split(separator: ",").map(String.init)
            let coords = String(fields[1])
            let name = String(fields[2])
            let comments = fields.count > 3 ? String(fields[3]) : ""
            out.append(
                Zone1970Entry(
                    countries: countries, coordinates: coords, name: name, comments: comments))
        }
        return out
    }
}

/// One `zone1970.tab` row: the countries, the coordinates, the zone name,
/// and any comments.
public struct Zone1970Entry: Sendable, Equatable {
    public let countries: [String]
    public let coordinates: String
    public let name: String
    public let comments: String

    public init(countries: [String], coordinates: String, name: String, comments: String) {
        self.countries = countries
        self.coordinates = coordinates
        self.name = name
        self.comments = comments
    }
}

public enum DatabaseError: Error, CustomStringConvertible {
    case cannotEnumerate(String)
    case bundleNotFound

    public var description: String {
        switch self {
        case .cannotEnumerate(let path): return "cannot enumerate \(path)"
        case .bundleNotFound: return "TZData bundle not found"
        }
    }
}

/// The root URL of the bundled zoneinfo tree.
enum TZDataRoot {
    static func url() throws -> URL {
        guard let res = TZData.bundle.url(forResource: "Resources", withExtension: nil) else {
            throw DatabaseError.bundleNotFound
        }
        return res.appendingPathComponent("zoneinfo")
    }
}