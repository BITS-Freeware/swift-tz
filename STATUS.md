# Status

- **Current milestone:** M0
- **Last done:** M0 skeleton (2026-12-26): packages TZ and TZData, vendored tzdata/tzcode 2026f, scripts/build-data.sh + check.sh + run-bounded.py + compact-zdump.py, CI (ubuntu + macos), 601 compiled zones + 601 zone fixtures + 601 footer fixtures, conformance harness stub. `scripts/check.sh` passes locally.
- **Next step:** M0 closeout — record the starting pass counts here, push, confirm CI green on both platforms.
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
