# Vendored tzcode

Source: https://data.iana.org/time-zones/releases/tzcode2026f.tar.gz
Release: tzcode 2026f (https://data.iana.org/time-zones; public domain)
SHA-256 of the tarball: 5a18da01393679ef2559214dc687563f7f3d05691f6f58b7fbc0166f3e796cd6

Files taken verbatim: zic.c, zdump.c, localtime.c, private.h, tzfile.h,
tzdir.h, version.h, strftime.c, asctime.c, difftime.c, date.c, Makefile,
LICENSE, README, NEWS.

These are test tooling only: `scripts/build-data.sh` builds `zic` and
`zdump` from them to compile the data and produce the conformance
fixtures. They are never part of a product.
