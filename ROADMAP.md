# Roadmap

Goal: `swift-tz` 0.1.0 is a dependency-free Swift library (5.10+, macOS 13+, iOS 16+, and Linux) that reads time zone data exactly as RFC 9636 (the Time Zone Information Format, TZif) and POSIX TZ rules define it, ships the IANA time zone database at one pinned release, and converts between UTC and local time with identical results on every platform.

Fixed choices:
- Swift Package Manager only, with two library products: `TZ` (the format, the rules, and conversion) and `TZData` (the bundled database as a package resource). MIT license.
- No dependencies outside the Swift standard library and Foundation, and never Foundation's `TimeZone`, `Calendar`, or `DateFormatter` in the library: they follow each platform's own copy of the database. A test may compare with them, but never as an oracle.
- The IANA tz database (https://www.iana.org/time-zones; `tzdata` and `tzcode`, public domain) at the latest release when M0 starts, pinned in one place and named in `Tests/Conformance/SOURCE.md`. The default build (no `backzone`), with every link.
- The specifications: RFC 9636 (TZif versions 1 to 4) and the POSIX TZ string as RFC 9636 §3.3.1 extends it. Name them in `docs/SPEC.md` and cite sections by number.
- `scripts/build-data.sh` builds `zic` and `zdump` from the vendored `tzcode` with the runner's C compiler (no setup action), compiles the vendored `tzdata` into TZif files under `Sources/TZData/`, and writes the `zdump` fixtures. `scripts/check.sh` runs it and fails on any difference with what's committed. The C sources are test tooling only and never part of a product.
- Times are an `Int64` count of seconds since 1970-01-01 UTC (leap seconds as TZif records them, with the "right/" zones only as an option). Local times are a plain year, month, day, hour, minute, and second. Local-to-UTC conversion takes a disambiguation choice, as RFC 9557 and JavaScript's Temporal define one: `compatible`, `earlier`, `later`, or `reject`, for both the gap and the overlap.
- `scripts/check.sh` runs exactly what CI runs (`ubuntu-latest` and `macos-latest`, free on public repositories). It runs `swift test` through `scripts/run-bounded.py`.
- Malformed TZif data is an error with the offset and the rule it breaks, never a crash or a hang.

Oracles:
- **`zdump`.** For every zone and link, `zdump -v -c 1800,2100` from the vendored `tzcode`, run on the compiled data, written to compact fixtures (one file per zone, committed). Every transition's UTC time, offset, abbreviation, and DST flag must match, both from the TZif transitions and, past the last one, from the POSIX TZ footer. A second pass to 2500 checks only the footer.
- **Conversion.** For every zone, every transition gives local-to-UTC cases on both sides of it, in the gap, and in the overlap, with the answer each disambiguation choice must give, generated from the `zdump` data by a committed script that states the rule.
- **The RFC's own example files** (its appendix of example TZif data) as byte-exact tests.
- **The TZif files `zic` writes for each version** (`-b fat` and `-b slim`), and hand-built files for every check the RFC makes (bad magic, counts that disagree, unsorted transitions, a bad footer), each with its exact error.
- **Platform files.** On macOS and Linux, read every file under the system's `zoneinfo` directory without an error. Compare nothing: their release differs from ours.
- **Fuzzing.** 100,000 mutated TZif files and TZ strings (seeded) never crash or hang; record the run in `docs/FUZZ.md`.

Cases expected to fail for now are listed in `Tests/Conformance/expected-failures.txt`, one zone, case, and reason per line, and are never skipped silently. The harness fails on any failing case the list doesn't name, and on any listed case that passes, so the list only ever shrinks.

## M0: Skeleton, data, and CI
Packages `TZ` and `TZData`, `scripts/check.sh`, `scripts/build-data.sh`, `.github/workflows/ci.yml` (actions pinned to SHAs, `contents: read`), the vendored `tzdata` and `tzcode` with `SOURCE.md`, the compiled data and fixtures, and a harness that prints the pass count per zone. Every case fails at first, so list them all.
Done when: `scripts/check.sh` passes locally and on CI, and `STATUS.md` records the starting pass counts.

## M1: TZif
A reader for versions 1 to 4: the header, both data blocks, transitions, local time types, abbreviations, leap-second records, the UT and standard indicators, and the footer, with every check RFC 9636 makes, including version 4's leap-second table rules.
Done when: every compiled file and every RFC example reads, every hand-built bad file fails with its error, and each check has a test.

## M2: POSIX TZ strings
Parse and evaluate the TZ string with the RFC 9636 extensions: quoted abbreviations, the `Jn`, `n`, and `Mm.w.d` rules, hours from -167 to 167, DST all year, and negative offsets. Find the offset at any instant, and every transition in a year.
Done when: the footer pass to 2500 matches `zdump` for every zone, and unit tests cover each rule form.

## M3: UTC to local
Offset, abbreviation, and DST flag at any instant, from the transitions and then the footer, with a fast search over transitions. The database as a value: zone names, links, `zone1970.tab` and `zone.tab` metadata, and loading from `TZData` or from a directory.
Done when: every `zdump` transition from 1800 to 2100 matches for every zone and link.

## M4: Local to UTC
Every local time maps to zero, one, or two instants; the disambiguation choices pick one or report the gap or overlap. Also list a zone's transitions in a range, for calendars.
Done when: every conversion case passes and `expected-failures.txt` is empty.

## M5: Limits, fuzzing, and performance
Limits on file size, transition count, and abbreviation length, each with a test. Run and record the 100,000-input fuzz. A benchmark converts 10 million random instants and local times across all zones, records release-mode throughput in `docs/PERF.md`, and runs in quick mode in `scripts/check.sh`.
Done when: the fuzz run is recorded with zero crashes and hangs, each limit has a test, and lookup time grows no more than logarithmically in the transition count (shown by a test).

## M6: Documentation and 0.1.0
README API guide with examples verified against the real API by a test, a note on updating the pinned release, `CHANGELOG.md`, and tag `v0.1.0`.
Done when: the tag is pushed on a commit whose CI is green on both platforms, and `expected-failures.txt` is still empty. Then list "Move to BITS-Freeware" under Needs the Maintainer.
