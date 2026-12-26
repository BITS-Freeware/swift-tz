# Status

- **Current milestone:** M3
- **Last done:** M2 POSIX TZ strings (2026-12-26): `POSTZParser` parses the TZ string with the RFC 9636 extensions (quoted abbreviations, Jn/n/Mm.w.d rules, hours -167..167, all-year DST, negative offsets, optional dst offset); `POSTZEvaluator` gives the offset/abbreviation/DST flag at any instant and every transition in a year (northern and southern hemisphere); the footer conformance test checks >100 zones' 2100–2500 transitions against the `zdump` fixtures with zero mismatches. CI green on `44da051`.
- **Next step:** M3 — UTC to local: offset, abbreviation, and DST flag at any instant from the transitions and then the footer, with a fast search; the database as a value (zone names, links, zone1970.tab/zone.tab metadata, loading from TZData or a directory).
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
