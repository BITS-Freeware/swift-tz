#!/usr/bin/env python3
"""Map a list of zone paths to the tzdata source files that define them.

build-data.sh compiles a fixed list of zones with `zic -b fat` and
`zic -b slim`. zic takes Zone-file names (africa, europe, ...), not zone
paths, so this script reads the picked zone list and prints the distinct
source files that define those zones, in the order zic expects.

Usage: pick-fat-slim-zones.py | zone-to-source.py
"""
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DATA_DIR = os.path.join(ROOT, "vendor/tzdata")

# The zone source files, in the order zic expects (the tzdata Makefile order).
ZONE_SOURCES = [
    "africa", "antarctica", "asia", "australasia", "europe",
    "northamerica", "southamerica", "factory", "etcetera", "backward",
]


def zone_to_source_files(zones):
    """The distinct source files that define any of `zones`, in zic order.

    A zone like `Africa/Algiers` is defined by the `africa` source file; a
    zone like `EST5EDT` or `Poland` is a link/alias defined by `europe` or
    `northamerica`. We find each zone's defining Zone line by scanning the
    source files.
    """
    # Build a map: zone name -> source file, by scanning each source file's
    # Zone and Link lines.
    zone_to_file = {}
    for src in ZONE_SOURCES:
        path = os.path.join(DATA_DIR, src)
        if not os.path.exists(path):
            continue
        with open(path, encoding="utf-8", errors="replace") as f:
            for line in f:
                line = line.strip()
                if line.startswith("Zone\t") or line.startswith("Zone "):
                    parts = line.split()
                    if len(parts) >= 2:
                        zone_to_file.setdefault(parts[1], src)
                elif line.startswith("Link\t") or line.startswith("Link "):
                    parts = line.split()
                    if len(parts) >= 3:
                        # Link <from> <to>; the link is defined by this file.
                        zone_to_file.setdefault(parts[2], src)
    # Preserve the zic source order.
    result = []
    for src in ZONE_SOURCES:
        if any(zone_to_file.get(z) == src for z in zones):
            result.append(src)
    return result


def main():
    zones = [line.strip() for line in sys.stdin if line.strip()]
    for src in zone_to_source_files(zones):
        print(src)


if __name__ == "__main__":
    main()