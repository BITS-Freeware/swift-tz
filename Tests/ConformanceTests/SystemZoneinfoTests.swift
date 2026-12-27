import XCTest

@testable import TZ

/// M7 gate 4: the platform's own zoneinfo database.
///
/// On macOS and Linux the system keeps a zoneinfo directory (`/usr/share/
/// zoneinfo`, which on macOS is a symlink to `/var/db/timezone/zoneinfo`).
/// This test walks that directory, following its symbolic links, reads every
/// file that is a TZif file by its magic, and fails on any error. It compares
/// nothing against the bundled database — the point is that the reader handles
/// whatever the platform ships, including files this repository has never seen.
///
/// The test is skipped, with a printed note, only when the directory is
/// missing (a platform without a system zoneinfo).
final class SystemZoneinfoTests: XCTestCase {
    /// The system zoneinfo directory candidates, in order.
    private let candidates = [
        "/usr/share/zoneinfo",
        "/var/db/timezone/zoneinfo",
        "/etc/zoneinfo",
    ]

    private func systemZoneinfoDir() -> String? {
        for c in candidates {
            if FileManager.default.fileExists(atPath: c) {
                // Resolve symbolic links: on macOS /usr/share/zoneinfo is a
                // symlink, and FileManager.enumerator returns nothing for a
                // symlinked directory unless the path is resolved first.
                return (c as NSString).resolvingSymlinksInPath
            }
        }
        return nil
    }

    /// Read every TZif file in the system zoneinfo directory; fail on any
    /// error. Skip the test only when the directory is missing.
    func testEverySystemZoneinfoFileReads() throws {
        guard let dir = systemZoneinfoDir() else {
            print("NOTE: no system zoneinfo directory found; skipping")
            return
        }
        let fm = FileManager.default
        // Follow symbolic links: enumerate with relationships that resolve them.
        guard let en = fm.enumerator(
            at: URL(fileURLWithPath: dir),
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles])
        else {
            XCTFail("cannot enumerate \(dir)")
            return
        }
        var read = 0
        var skipped = 0
        var errors: [String] = []
        for case let url as URL in en {
            // Resolve symbolic links and check it is a regular file.
            let resolved = url.resolvingSymlinksInPath()
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: resolved.path, isDirectory: &isDir),
                  !isDir.boolValue else { continue }
            // Skip by magic: only read files that start with "TZif".
            guard let handle = try? FileHandle(forReadingFrom: resolved),
                  let magic = try? handle.read(upToCount: 4),
                  magic.count == 4 else {
                skipped += 1
                continue
            }
            try? handle.close()
            guard magic == Data([0x54, 0x5A, 0x69, 0x66]) else {  // "TZif"
                skipped += 1
                continue
            }
            // Read the whole file and parse it.
            let data = try Data(contentsOf: resolved)
            let bytes = [UInt8](data)
            do {
                _ = try Zone(name: resolved.lastPathComponent, bytes: bytes)
                read += 1
            } catch {
                errors.append("\(resolved.path): \(error)")
            }
        }
        XCTAssertGreaterThan(read, 100, "too few system zoneinfo files read: \(read)")
        XCTAssertTrue(errors.isEmpty, "system zoneinfo read errors:\n" + errors.prefix(20).joined(separator: "\n"))
        print("NOTE: read \(read) system zoneinfo files, skipped \(skipped) non-TZif")
    }
}