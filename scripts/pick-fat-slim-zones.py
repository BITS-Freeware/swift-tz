#!/usr/bin/env python3
"""The fixed list of zones for the fat/slim file-form fixtures.

The list is committed (scripts/fat-slim-zones.txt) so that `zic -b fat` and
`zic -b slim` compile the SAME zone set on every platform. Computing the list
from the compiled zoneinfo tree would make it platform-dependent: the tree is
rebuilt by `zic` on each platform, and the set of zones (and the backward
links) can differ, so `build-data.sh --check` would see a difference on a
clean checkout. Every zone in the list is defined in the vendored tzdata
source files, so it exists on every platform.

The list covers every distinct footer TZ-string form (94 forms), plus the
fixed-offset zone HST, which has no future transitions.

This script prints the list, one zone path per line, sorted. build-data.sh
reads it.
"""
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LIST = os.path.join(ROOT, "scripts/fat-slim-zones.txt")


def main():
    with open(LIST) as f:
        zones = [line.strip() for line in f if line.strip()]
    for z in sorted(zones):
        print(z)


if __name__ == "__main__":
    main()