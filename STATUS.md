# Status

- **Current milestone:** M5
- **Last done:** M5 limits, fuzzing, performance (2026-12-26): `TZifLimits` caps file size, transition/type/leap/designation counts, and abbreviation length (each with a test); the 100,000-input seeded fuzz run recorded in `docs/FUZZ.md` with 0 crashes and 0 hangs; the 10M-op benchmark recorded in `docs/PERF.md` (13.3M UTC→local/s, 10.9M local→UTC/s across 598 zones); `LookupGrowthTests` shows lookup grows logarithmically in the transition count; a quick-mode benchmark runs in `scripts/check.sh`. `scripts/check.sh` green.
- **Next step:** M5 closeout — push, confirm CI green; then M6 (documentation and 0.1.0).
- **Blocked on:** nothing.

## Starting pass counts (M0)

- Compiled zones: 601 (598 zone files + zone.tab + zone1970.tab + iso3166.tab).
- Zone fixtures (zdump -v -c 1800,2100): 601.
- Footer fixtures (zdump -v -c 2100,2500): 601.
- Harness tests passing: 2 (testEveryZoneHasAFixture, testZoneCount).
- Conformance cases passing: 0 (the reader does not exist; see
  Tests/Conformance/expected-failures.txt).

## Needs the Maintainer

- Nothing yet.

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
