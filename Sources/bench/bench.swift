// The benchmark: convert 10 million random instants and local times across
// all zones, and record release-mode throughput (ROADMAP.md M5). Run via
// `swift run -c release bench`.
//
// The benchmark is deterministic (a seeded generator) so a recorded number
// reproduces. It measures UTC-to-local (Zone.localTime) and local-to-UTC
// (Zone.resolve) across every compiled zone.

import Foundation
import TZ
import TZData

@main
struct Bench {
    static func main() {
        // Quick mode: a short run for scripts/check.sh. The full 10M-op
        // record is docs/PERF.md.
        let quick = CommandLine.arguments.contains("quick")
        // Load every zone.
        var zones: [Zone] = []
        do {
            guard let res = TZData.bundle.url(forResource: "Resources", withExtension: nil) else {
                FileHandle.standardError.write("no bundle\n".data(using: .utf8)!)
                exit(1)
            }
            let root = res.appendingPathComponent("zoneinfo")
            let fm = FileManager.default
            if let en = fm.enumerator(at: root, includingPropertiesForKeys: nil) {
                for case let file as URL in en {
                    var isDir: ObjCBool = false
                    guard fm.fileExists(atPath: file.path, isDirectory: &isDir), !isDir.boolValue
                    else { continue }
                    let name = file.path.replacingOccurrences(of: root.path + "/", with: "")
                    if name.hasSuffix(".tab") { continue }
                    let bytes = [UInt8](try Data(contentsOf: file))
                    if let z = try? Zone(name: name, bytes: bytes) {
                        zones.append(z)
                    }
                }
            }
        } catch {
            FileHandle.standardError.write("load failed: \(error)\n".data(using: .utf8)!)
            exit(1)
        }
        guard !zones.isEmpty else {
            FileHandle.standardError.write("no zones\n".data(using: .utf8)!)
            exit(1)
        }

        let total = quick ? 200_000 : 10_000_000
        var rng = SeededGenerator(seed: 0xB3AC1)

        // UTC-to-local: 10M random instants across the zones.
        var utcStart = ContinuousClock.now
        var utcCount = 0
        for _ in 0 ..< total {
            let z = zones[Int.random(in: 0 ..< zones.count, using: &rng)]
            let instant = Int64.random(in: -1_000_000_000 ... 2_000_000_000, using: &rng)
            _ = z.localTime(at: instant)
            utcCount += 1
        }
        let utcElapsed = ContinuousClock.now - utcStart

        // Local-to-UTC: 10M random local times across the zones.
        var l2uStart = ContinuousClock.now
        var l2uCount = 0
        for _ in 0 ..< total {
            let z = zones[Int.random(in: 0 ..< zones.count, using: &rng)]
            let local = Int64.random(in: -1_000_000_000 ... 2_000_000_000, using: &rng)
            _ = z.resolve(local)
            l2uCount += 1
        }
        let l2uElapsed = ContinuousClock.now - l2uStart

        let utcSeconds = Double(utcElapsed.components.attoseconds) / 1e18
        let l2uSeconds = Double(l2uElapsed.components.attoseconds) / 1e18
        print(String(format: "zones: %d", zones.count))
        print(String(format: "utc-to-local: %d conversions in %.3f s = %.0f/s",
                     utcCount, utcSeconds, Double(utcCount) / max(utcSeconds, 1e-9)))
        print(String(format: "local-to-utc: %d conversions in %.3f s = %.0f/s",
                     l2uCount, l2uSeconds, Double(l2uCount) / max(l2uSeconds, 1e-9)))
    }
}

/// A seeded random number generator (SplitMix64).
struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) {
        state = seed == 0 ? 0x9E3779B97F4A7C15 : seed
    }
    mutating func next() -> UInt64 {
        state = state &+ 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}