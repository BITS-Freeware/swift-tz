import XCTest

@testable import TZ
@testable import TZData

/// M7 gate 2: the fat and slim file forms.
///
/// `build-data.sh` compiles a fixed list of zones (one per footer form, plus
/// fixed-offset and leap-second zones) with `zic -b fat` and `zic -b slim`
/// into `Fixtures/FileForms/{fat,slim}/`. Each fat and slim file must read
/// and give the same transitions and footer as the default build under
/// `Sources/TZData/Resources/zoneinfo/`. A fat file carries the version-4
/// 64-bit wall and standard-time blocks in addition to the version-2 block;
/// a slim file carries only the version-2 block (the default form). The
/// transitions and footer are the same in all three; only the file layout
/// differs.
final class FileFormsConformanceTests: XCTestCase {
    /// The ranges the transition comparison covers: the same 1800–2100 and
    /// 2100–2500 the zdump fixtures use.
    private static let from1800: Int64 = -5364662400
    private static let to2100: Int64 = 4102444800
    private static let from2100: Int64 = 4102444800
    private static let to2500: Int64 = 16725225600

    /// The zone paths under FileForms/{fat,slim}/, sorted.
    private func fileFormZones(form: String) throws -> [String] {
        let dir = try XCTUnwrap(
            Bundle.module.url(forResource: "Fixtures", withExtension: nil)?
                .appendingPathComponent("FileForms/\(form)"))
        let fm = FileManager.default
        guard let en = fm.enumerator(at: dir, includingPropertiesForKeys: nil) else { return [] }
        var out: [String] = []
        for case let url as URL in en {
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: url.path, isDirectory: &isDir), !isDir.boolValue else { continue }
            out.append(url.path.replacingOccurrences(of: dir.path + "/", with: ""))
        }
        return out.sorted()
    }

    /// The default compiled zone for a zone path.
    private func defaultZone(_ name: String) throws -> Zone {
        let root = try XCTUnwrap(
            TZData.bundle.url(forResource: "Resources", withExtension: nil)?
                .appendingPathComponent("zoneinfo"))
        let bytes = [UInt8](try Data(contentsOf: root.appendingPathComponent(name)))
        return try Zone(name: name, bytes: bytes)
    }

    /// A fat or slim file-form zone, read from the fixture tree.
    private func fileFormZone(form: String, name: String) throws -> Zone {
        let url = try XCTUnwrap(
            Bundle.module.url(forResource: "Fixtures", withExtension: nil)?
                .appendingPathComponent("FileForms/\(form)/\(name)"))
        let bytes = [UInt8](try Data(contentsOf: url))
        return try Zone(name: name, bytes: bytes)
    }

    /// Every fat and slim file reads, and gives the same transitions and
    /// footer as the default build. Fails on the first zone that does not.
    func testFatAndSlimMatchDefault() throws {
        for form in ["fat", "slim"] {
            let zones = try fileFormZones(form: form)
            XCTAssertFalse(zones.isEmpty, "no \(form) file-form fixtures found")
            XCTAssertGreaterThanOrEqual(zones.count, 30, "too few \(form) file-form zones: \(zones.count)")
            for name in zones {
                let def = try defaultZone(name)
                let ff = try fileFormZone(form: form, name: name)
                // The footer TZ string must be the same.
                XCTAssertEqual(
                    ff.posix?.standardName, def.posix?.standardName,
                    "\(form)/\(name): footer standard name differs")
                XCTAssertEqual(
                    ff.posix?.daylightName, def.posix?.daylightName,
                    "\(form)/\(name): footer daylight name differs")
                XCTAssertEqual(
                    ff.posix?.standardOffset, def.posix?.standardOffset,
                    "\(form)/\(name): footer standard offset differs")
                // The transitions over both ranges must be the same, entry by
                // entry.
                let defTrans = def.transitions(inRange: Self.from1800, to: Self.to2500)
                let ffTrans = ff.transitions(inRange: Self.from1800, to: Self.to2500)
                XCTAssertEqual(
                    ffTrans.map { $0.utc }, defTrans.map { $0.utc },
                    "\(form)/\(name): transition instants differ")
                XCTAssertEqual(
                    ffTrans.map { $0.offset }, defTrans.map { $0.offset },
                    "\(form)/\(name): transition offsets differ")
                XCTAssertEqual(
                    ffTrans.map { $0.abbreviation }, defTrans.map { $0.abbreviation },
                    "\(form)/\(name): transition abbreviations differ")
                XCTAssertEqual(
                    ffTrans.map { $0.isDST }, defTrans.map { $0.isDST },
                    "\(form)/\(name): transition DST flags differ")
            }
        }
    }

    /// A fat file is larger than its slim counterpart for a zone with a
    /// transition table (the fat form carries the version-4 blocks). This
    /// checks the fixtures really are the two forms, not two copies of the
    /// same file.
    func testFatFilesAreLargerThanSlim() throws {
        let fat = try fileFormZones(form: "fat")
        let slim = try fileFormZones(form: "slim")
        XCTAssertEqual(Set(fat), Set(slim), "fat and slim zone sets differ")
        var largerCount = 0
        for name in fat {
            let fatURL = try XCTUnwrap(
                Bundle.module.url(forResource: "Fixtures", withExtension: nil)?
                    .appendingPathComponent("FileForms/fat/\(name)"))
            let slimURL = try XCTUnwrap(
                Bundle.module.url(forResource: "Fixtures", withExtension: nil)?
                    .appendingPathComponent("FileForms/slim/\(name)"))
            let fatSize = try XCTUnwrap(
                FileManager.default.attributesOfItem(atPath: fatURL.path)[.size] as? Int)
            let slimSize = try XCTUnwrap(
                FileManager.default.attributesOfItem(atPath: slimURL.path)[.size] as? Int)
            // A zone with transitions is larger fat than slim; a fixed-offset
            // zone with no transitions is the same size. At least one zone in
            // the set must be larger.
            if fatSize > slimSize { largerCount += 1 }
        }
        XCTAssertGreaterThan(largerCount, 0, "no fat file is larger than its slim counterpart")
    }
}