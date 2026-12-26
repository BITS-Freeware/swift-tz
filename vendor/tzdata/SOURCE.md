# Vendored tzdata

Source: https://data.iana.org/time-zones/releases/tzdata2026f.tar.gz
Release: tzdata 2026f (https://data.iana.org/time-zones; public domain)
SHA-256 of the tarball: 01b4a91cec5167ed48c11e8ab78f2048cead78ce94b0cafcad0ae8c5a3044d3d

Files taken verbatim: africa, antarctica, asia, australasia, europe,
northamerica, southamerica, factory, etcetera, backward, leapseconds,
zone.tab, zone1970.tab, iso3166.tab, LICENSE, README, NEWS, Makefile.

`scripts/build-data.sh` compiles these into the TZif files under
`Sources/TZData/Resources/` and writes the `zdump` fixtures under
`Tests/ConformanceTests/Fixtures/`. The default build (no `backzone`).
