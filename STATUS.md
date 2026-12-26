# Status

- **Current milestone:** M1
- **Last done:** M0 closeout (2026-12-26): CI green on `0564acb` (ubuntu + macos), `scripts/check.sh` green locally, starting pass counts recorded below.
- **Next step:** M1 — the TZif reader (RFC 9636 versions 1–4).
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
