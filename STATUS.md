# Status

- **Current milestone:** M7 (Close the gaps, 0.1.1), added after a review of 0.1.0.
- **Last done:** M7 gate 3 (conversion cases, 2026-12-26): `scripts/make-conversion-cases.py` derives 319,565 local-to-UTC cases from the zdump fixtures only (one second and one hour on each side of every transition, the middle of each gap, the middle of each overlap), with the answer for compatible, earlier, later, and reject; `ConversionCasesConformanceTests` checks every case against the library. The cases exposed and fixed three `resolve` bugs: local times before the first transition (the LMT era), the footer consulted for table-region local times, and the footer candidate search missing instants away from a transition. `resolve` now searches a window around the local time and verifies every candidate with `localTime`. check.sh green.
- **Next step:** M7 gate 4: walk the system zoneinfo on macOS/Linux, read every TZif file, fail on any error, skip with a note only if the directory is missing.
- **Blocked on:** nothing.

## Starting pass counts (M0)

- Compiled zones: 601 (598 zone files + zone.tab + zone1970.tab + iso3166.tab).
- Zone fixtures (zdump -v -c 1800,2100): 601.
- Footer fixtures (zdump -v -c 2100,2500): 601.
- Harness tests passing: 2 (testEveryZoneHasAFixture, testZoneCount).
- Conformance cases passing: 0 (the reader does not exist; see
  Tests/Conformance/expected-failures.txt).

## Needs the Maintainer

- Move to BITS-Freeware (after M7 and `v0.1.1`).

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
- 2026-12-26: M7 gate 1 — entry-by-entry conformance (transitions(inRange:),
  fail on unloadable zone, exact fixture zone set), check.sh green.
- 2026-12-26: M7 gate 2 — fat and slim file forms (94 zones, FileForms
  fixtures, FileFormsConformanceTests, --check covers them), check.sh green.
- 2026-12-26: M7 gate 3 — conversion cases (make-conversion-cases.py, 319,565
  cases from the fixtures only, ConversionCasesConformanceTests), fixed three
  resolve bugs (LMT era, footer guard, footer candidate search), check.sh green.
