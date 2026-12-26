# Changelog

## 0.1.0

The first release: a dependency-free Swift library that reads time zone data
exactly as RFC 9636 (TZif) and POSIX TZ rules define it, ships the IANA time
zone database at one pinned release, and converts between UTC and local time
with identical results on every platform.

- **TZ** — the TZif reader (versions 1 to 4, every RFC 9636 check, with
  limits on file size, counts, and abbreviation length), the POSIX TZ string
  parser and evaluator (the RFC 9636 extensions: quoted abbreviations, the
  `Jn`, `n`, and `Mm.w.d` rules, hours -167 to 167, all-year DST, negative
  offsets), and UTC-to-local and local-to-UTC conversion with the
  disambiguation choices RFC 9557 and Temporal define.
- **TZData** — the IANA time zone database at release 2026f, bundled as a
  package resource, with the `zone1970.tab` metadata.
- Conformance held to the reference `zdump`: every compiled zone reads, every
  `zdump` transition from 1800 to 2100 matches for every zone and link, the
  footer pass to 2500 matches, and the five RFC 9636 Appendix B examples read
  byte-exact. A 100,000-input seeded fuzz run records zero crashes and hangs.
- Works on macOS 13+, iOS 16+, and Linux. No dependencies outside the Swift
  standard library and Foundation.