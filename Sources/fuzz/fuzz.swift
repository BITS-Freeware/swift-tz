// The TZif fuzz harness: feed mutated inputs to the reader and the POSIX TZ
// parser, and report crashes and hangs. Run via scripts/fuzz.py or
// `swift run -c release fuzz <inputs> <seed>`.
//
// The fuzzer is deterministic: a seeded generator derives every mutation, so
// a recorded run reproduces. It mutates real compiled zone files and real TZ
// strings. Every input is caught: the reader and parser throw TZifError on
// bad data and never crash, so a crash here is a bug in the library.

import Foundation
import TZ
import TZData

@main
struct Fuzz {
    static func main() {
        let args = CommandLine.arguments
        guard args.count >= 3,
              let inputs = Int(args[1]),
              let seed = Int(args[2])
        else {
            FileHandle.standardError.write("usage: fuzz <inputs> <seed>\n".data(using: .utf8)!)
            exit(2)
        }

        // Collect the real zone files and their TZ strings.
        var zoneFiles: [(name: String, bytes: [UInt8])] = []
        var tzStrings: [String] = []
        do {
            guard let res = TZData.bundle.url(forResource: "Resources", withExtension: nil) else {
                throw DatabaseError.bundleNotFound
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
                    zoneFiles.append((name, bytes))
                    if let f = try? TZifReader.parse(bytes), let tz = f.tzString, !tz.isEmpty {
                        tzStrings.append(tz)
                    }
                }
            }
        } catch {
            FileHandle.standardError.write("cannot load zones: \(error)\n".data(using: .utf8)!)
            exit(1)
        }

        guard !zoneFiles.isEmpty else {
            FileHandle.standardError.write("no zone files found\n".data(using: .utf8)!)
            exit(1)
        }

        var rng = SeededGenerator(seed: UInt64(bitPattern: Int64(seed)))
        var crashes = 0
        var parsed = 0
        var rejected = 0

        for i in 0 ..< inputs {
            // Alternate between mutating a zone file and a TZ string.
            if i % 2 == 0, !zoneFiles.isEmpty {
                let z = zoneFiles[Int.random(in: 0 ..< zoneFiles.count, using: &rng)]
                var bytes = mutateBytes(z.bytes, using: &rng)
                do {
                    _ = try TZifReader.parse(bytes)
                    parsed += 1
                } catch is TZifError {
                    rejected += 1
                } catch {
                    crashes += 1
                    FileHandle.standardError.write(
                        "CRASH (zone \(z.name)): \(error)\n".data(using: .utf8)!)
                }
            } else if !tzStrings.isEmpty {
                let tz = tzStrings[Int.random(in: 0 ..< tzStrings.count, using: &rng)]
                let mutated = mutateString(tz, using: &rng)
                // The parser returns nil on bad input; it must never crash.
                _ = POSTZParser.parse(mutated)
                parsed += 1
            }
        }

        print("fuzz: \(inputs) inputs, \(parsed) parsed, \(rejected) rejected, \(crashes) crashes")
        if crashes > 0 {
            exit(1)
        }
    }

    /// Mutate a byte array: flip a few random bytes, optionally truncate, or
    /// bump a count field.
    static func mutateBytes(_ bytes: [UInt8], using rng: inout SeededGenerator) -> [UInt8] {
        guard !bytes.isEmpty else { return bytes }
        var out = bytes
        let mutations = Int.random(in: 1 ... 8, using: &rng)
        for _ in 0 ..< mutations {
            let i = Int.random(in: 0 ..< out.count, using: &rng)
            out[i] = UInt8.random(in: 0 ... 255, using: &rng)
        }
        // Sometimes truncate.
        if Bool.random(using: &rng), out.count > 8 {
            out = Array(out.prefix(Int.random(in: 8 ..< out.count, using: &rng)))
        }
        return out
    }

    /// Mutate a TZ string: change or delete a character, or truncate.
    static func mutateString(_ s: String, using rng: inout SeededGenerator) -> String {
        var chars = Array(s)
        guard !chars.isEmpty else { return s }
        let mutations = Int.random(in: 1 ... 4, using: &rng)
        for _ in 0 ..< mutations {
            let i = Int.random(in: 0 ..< chars.count, using: &rng)
            let choice = Int.random(in: 0 ... 2, using: &rng)
            switch choice {
            case 0:
                chars[i] = Character(Unicode.Scalar(UInt8.random(in: 0x20 ... 0x7E, using: &rng)))
            case 1: chars.remove(at: i)
            default:
                chars.insert(
                    Character(Unicode.Scalar(UInt8.random(in: 0x20 ... 0x7E, using: &rng))), at: i)
            }
            if chars.isEmpty { break }
        }
        return String(chars)
    }
}

/// A seeded random number generator (SplitMix64), so the fuzz run is
/// deterministic and reproducible.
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