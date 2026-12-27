# Changelog

## 0.1.1

Closes the gaps a review of 0.1.0 found, held to the reference `zdump` and
the RFC 9636 text for every zone, file form, conversion, and platform file.

- **Every zone and link, entry by entry.** The UTC-to-local and footer
  conformance tests now fail on any zone that does not load, assert that the
  zones and links checked are exactly the zones and links in the fixtures,
  and compare the library's full transition list against the fixture's list
  entry by entry from 1800 to 2100 and from 2100 to 2500 — so an extra, a
  missing, or a moved transition fails.
- **Fat and slim file forms.** `build-data.sh` compiles a fixed list of 94
  zones (one per footer TZ-string form, plus a fixed-offset zone) with
  `zic -b fat` and `zic -b slim`; a conformance test checks each reads and
  gives the same transitions and footer as the default build.
- **Generated conversion cases.** `scripts/make-conversion-cases.py` derives
  319,565 local-to-UTC cases from the `zdump` fixtures only — one second and
  one hour on each side of every transition, the middle of each gap, the
  middle of each overlap — with the answer for `compatible`, `earlier`,
  `later`, and `reject`; a conformance test checks every one. This exposed
  and fixed three `resolve` bugs (local times before the first transition,
  the footer consulted for table-region local times, and the footer
  candidate search missing instants away from a transition).
- **Platform files.** A test walks the system `zoneinfo` directory on macOS
  and Linux, reads every TZif file by its magic, and fails on any error.
- **Error locations.** Every hand-built bad file's error gives the byte
  offset and the RFC 9636 section, not only its message.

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