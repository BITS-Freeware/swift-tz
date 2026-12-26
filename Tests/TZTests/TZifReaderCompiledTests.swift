import XCTest

@testable import TZ
@testable import TZData

/// M1: every compiled zone file must read without error.
final class TZifReaderCompiledTests: XCTestCase {
    func testEveryCompiledZoneReads() throws {
        let zones = try allZoneURLs()
        XCTAssertFalse(zones.isEmpty)
        var failures: [String] = []
        for (name, url) in zones {
            do {
                _ = try TZifReader.parse(contentsOf: url)
            } catch {
                failures.append("\(name): \(error)")
            }
        }
        XCTAssertTrue(failures.isEmpty, "compiled zones that failed to read:\n" + failures.prefix(20).joined(separator: "\n"))
    }

    func testVersionDistribution() throws {
        let zones = try allZoneURLs()
        var versions = [Int: Int]()
        for (_, url) in zones {
            let f = try TZifReader.parse(contentsOf: url)
            versions[f.version, default: 0] += 1
        }
        // The 2026f default build is all version 2 (zic's default).
        XCTAssertGreaterThan(versions[2] ?? 0, 0, "no version 2 files: \(versions)")
    }

    func testEuropeBerlinReads() throws {
        let url = try XCTUnwrap(
            TZData.bundle.url(forResource: "Resources", withExtension: nil)?
                .appendingPathComponent("zoneinfo/Europe/Berlin"))
        let f = try TZifReader.parse(contentsOf: url)
        XCTAssertEqual(f.version, 2)
        XCTAssertNotNil(f.version2)
        // Berlin has transitions and a TZ string.
        XCTAssertGreaterThan(f.version2!.transitionTimes.count, 50)
        XCTAssertNotNil(f.tzString)
        XCTAssertFalse(f.tzString!.isEmpty)
    }

    private func allZoneURLs() throws -> [(String, URL)] {
        let root = try XCTUnwrap(
            TZData.bundle.url(forResource: "Resources", withExtension: nil)?
                .appendingPathComponent("zoneinfo"))
        let fm = FileManager.default
        var out: [(String, URL)] = []
        guard let en = fm.enumerator(at: root, includingPropertiesForKeys: nil) else { return [] }
        for case let file as URL in en {
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: file.path, isDirectory: &isDir), !isDir.boolValue else { continue }
            let name = file.path.replacingOccurrences(of: root.path + "/", with: "")
            if name.hasSuffix(".tab") { continue }
            out.append((name, file))
        }
        return out.sorted { $0.0 < $1.0 }
    }
}