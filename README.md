# swift-tz

Time zones for Swift, the same on every platform: the TZif format (RFC 9636), POSIX TZ rules, and the IANA time zone database at one pinned release, with UTC-to-local and local-to-UTC conversion held to the reference `zdump` output for every zone. No dependencies. Works on macOS, iOS, and Linux.

Status: 0.1.1. See `ROADMAP.md`, `STATUS.md`, and `CHANGELOG.md`. License: MIT.

## Install

Add the package to your `Package.swift`:

```swift
.dependencies: [
    .package(url: "https://github.com/BITS-Freeware/swift-tz.git", from: "0.1.1"),
]
```

and add `"TZ"` (the format, the rules, and conversion) and `"TZData"` (the
bundled database) to your target's dependencies.

## The database

`Database.load()` reads the database bundled with the package — every zone
and link in the pinned IANA release:

```swift
import TZ

let db = try Database.load()
db.names.count          // 598 zones and links
let berlin = db.zone(named: "Europe/Berlin")!
```

`Database.load(directory:)` reads any zoneinfo directory instead, following
name-only links the way a system directory stores them. `db.zone1970` carries
the `zone1970.tab` metadata (countries, coordinates, name, comments).

## UTC to local

A `Zone` gives the offset, abbreviation, and DST flag at any instant. Times
are an `Int64` count of seconds since 1970-01-01 UTC:

```swift
let lt = berlin.localTime(at: 1721044800)  // 2024-07-15T12:00:00Z
lt.offset          // 7200  (CEST, +2)
lt.abbreviation   // "CEST"
lt.isDST          // true
```

Past the last transition in the file, the rules come from the zone's POSIX TZ
string; before the first, from its first time type. The search over the
transition table is a binary search, so lookup is O(log n).

## Local to UTC

Every local time maps to zero, one, or two instants — a gap, a unique
instant, or an overlap. `Zone.resolve` reports which; `Zone.localToUTC`
applies a disambiguation choice, as RFC 9557 and JavaScript's Temporal define
one:

```swift
switch berlin.resolve(1710042600) {
case .instant(let utc):            // the normal case
case .gap(let transition):         // the clocks jumped over it
case .overlap(let earlier, let later):  // the clocks jumped back over it
}

let utc = try berlin.localToUTC(1710042600, choice: .compatible)
// .compatible, .earlier, .later pick one; .reject throws on a gap or overlap
```

## The format and the rules

`TZifReader.parse` reads a TZif file of version 1 to 4 with every check RFC
9636 makes; malformed data is a `TZifError` carrying the offset and the rule
it breaks, never a crash or a hang. `POSTZParser.parse` reads a POSIX TZ
string with the RFC 9636 extensions (quoted abbreviations, the `Jn`, `n`, and
`Mm.w.d` rules, hours from -167 to 167, all-year DST, negative offsets), and
`POSTZEvaluator` gives the offset at any instant and every transition in a
year.

## Updating the pinned release

The IANA time zone database is vendored at one pinned release under
`vendor/tzdata` and `vendor/tzcode` (each with a `SOURCE.md` pinning the
tarball URL and its SHA-256). To update:

1. Download the newest `tzdata<ver>.tar.gz` and `tzcode<ver>.tar.gz` from
   https://data.iana.org/time-zones/releases/, record their SHA-256, and
   replace the vendored files, updating each `SOURCE.md`.
2. Run `scripts/build-data.sh` to rebuild `zic`/`zdump`, recompile the data
   into `Sources/TZData/Resources/`, and rewrite the `zdump` fixtures.
3. Run `scripts/check.sh`; the conformance tests hold the result to `zdump`.

## Development

`scripts/check.sh` runs what CI runs: `build-data.sh --check`, the test
suite, and a quick benchmark. The fuzz run and the full benchmark are
recorded in `docs/FUZZ.md` and `docs/PERF.md`.