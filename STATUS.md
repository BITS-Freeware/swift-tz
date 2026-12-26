# Status

- **Current milestone:** M3
- **Last done:** M3 UTC-to-local core (2026-12-26): `Zone.localTime(at:)` gives the offset, abbreviation, and DST flag at any instant — binary search over the transition table, the POSIX footer evaluator past the last transition, time type 0 before the first. Designations resolved from the raw octets at the byte-offset `desigidx` (designations may overlap). `UTCToLocalConformanceTests` checks every zdump transition 1800–2100 for every zone: zero mismatches. `scripts/check.sh` green.
- **Next step:** M3 closeout — push, confirm CI green; then the database-as-a-value part (zone names, links, zone1970.tab/zone.tab metadata, loading from TZData or a directory) and M4 (local to UTC).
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
