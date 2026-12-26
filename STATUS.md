# Status

- **Current milestone:** M1
- **Last done:** M1 TZif reader (2026-12-26): `TZifReader` parses versions 1–4 with every RFC 9636 check; all 601 compiled zones read; the five RFC Appendix B examples read byte-exact (extracted by `scripts/extract-rfc-examples.py`); 13 hand-built bad files fail with their offset and rule. `scripts/check.sh` green (24 tests).
- **Next step:** M1 closeout — record pass counts, push, confirm CI green; then M2 (POSIX TZ strings).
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
