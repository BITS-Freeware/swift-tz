# Status

- **Current milestone:** M6
- **Last done:** M6 documentation and 0.1.0 (2026-12-26): README API guide with examples verified by `READMEExamplesTests`; a note on updating the pinned release; `CHANGELOG.md`; tag `v0.1.0` pushed on `45b93e4` (CI green on both platforms); `expected-failures.txt` empty. "Move to BITS-Freeware" is under Needs the Maintainer.
- **Next step:** none — every ROADMAP milestone (M0–M6) is done. Await the maintainer on the BITS-Freeware move; otherwise keep `scripts/check.sh` green.
- **Blocked on:** nothing.

## Starting pass counts (M0)

- Compiled zones: 601 (598 zone files + zone.tab + zone1970.tab + iso3166.tab).
- Zone fixtures (zdump -v -c 1800,2100): 601.
- Footer fixtures (zdump -v -c 2100,2500): 601.
- Harness tests passing: 2 (testEveryZoneHasAFixture, testZoneCount).
- Conformance cases passing: 0 (the reader does not exist; see
  Tests/Conformance/expected-failures.txt).

## Needs the Maintainer

- Move to BITS-Freeware (swift-tz 0.1.0 is tagged and CI-green; the repo is
  ready to move when Mahler says so).

## Log

- 2026-12-26: repository set up with README, AGENTS, ROADMAP, and STATUS.
- 2026-12-26: M0 skeleton — packages, vendored tzdata/tzcode 2026f, build
  and check scripts, CI, compiled data, fixtures, harness stub.
- 2026-12-26: M0 closeout — CI green on 0564acb, pass counts recorded.
- 2026-12-26: M1 TZif reader — versions 1–4, all RFC 9636 checks, 601
  compiled zones + 5 RFC examples + 13 bad files, check.sh green.
- 2026-12-26: M1 closeout — CI green on a18d9ee.
- 2026-12-26: M2 POSIX TZ strings — parser, evaluator, footer conformance
  (>100 zones, zero mismatches), check.sh green.
- 2026-12-26: M2 closeout — CI fix 44da051 (skip .tab fixtures), CI green.
- 2026-12-26: M3 UTC-to-local core — Zone.localTime, designation byte-offset
  resolution, footer fallback; every zdump transition matches, check.sh green.
- 2026-12-26: M3 database as a value — Database.load, links, zone1970.tab,
  6 tests, check.sh green.
- 2026-12-26: M4 local to UTC — resolve/localToUTC with disambiguation,
  expected-failures.txt empty, 5 tests, check.sh green.
- 2026-12-26: M5 limits, fuzzing, performance — TZifLimits + tests, 100k fuzz
  (0 crashes, docs/FUZZ.md), 10M benchmark (docs/PERF.md), logarithmic lookup
  test, quick bench in check.sh, check.sh green.
- 2026-12-26: M6 documentation — README API guide (examples verified by a
  test), pinned-release note, CHANGELOG.md, check.sh green.
- 2026-12-26: tagged v0.1.0 on 45b93e4 (CI green on both platforms);
  "Move to BITS-Freeware" listed under Needs the Maintainer. M0–M6 done.
