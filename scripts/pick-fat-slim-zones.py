#!/usr/bin/env python3
"""Pick a fixed set of zones for the fat/slim file-form fixtures.

The set must cover:
  - every distinct footer TZ-string form (so the footer parser is exercised
    on every shape zic emits),
  - zones with no footer (fixed-offset, no future transitions),
  - zones with leap seconds (built with -L leapseconds).

It prints one zone path per line, sorted. build-data.sh reads this list.
"""
import os
import struct
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ZONEINFO = os.path.join(ROOT, "Sources/TZData/Resources/zoneinfo")


def tzstring(path):
    """The footer TZ string of a compiled zone, or None if not a TZif file."""
    with open(path, "rb") as f:
        data = f.read()
    if data[:4] != b"TZif":
        return None
    # The footer is the text after the last NUL-terminated block; take the
    # last printable ASCII line.
    parts = data.split(b"\n")
    for p in reversed(parts):
        if p and all(32 <= c < 127 for c in p):
            return p.decode("ascii")
    return ""


def leapcnt(path):
    """The version-2 leap-second count, or 0."""
    with open(path, "rb") as f:
        data = f.read()
    if data[:4] != b"TZif":
        return 0
    i = data.find(b"TZif", 4)
    if i < 0:
        return 0
    return struct.unpack(">I", data[i + 28 : i + 32])[0]


def main():
    zones = []
    for dirpath, _dirnames, filenames in os.walk(ZONEINFO):
        for fn in filenames:
            if fn.endswith(".tab"):
                continue
            zones.append(os.path.relpath(os.path.join(dirpath, fn), ZONEINFO))

    # Group by footer form; pick one representative per form.
    from collections import defaultdict

    groups = defaultdict(list)
    for z in zones:
        ts = tzstring(os.path.join(ZONEINFO, z))
        if ts is None:
            continue
        groups[ts].append(z)

    picks = []
    seen = set()
    # Sort groups by size descending so the common forms come first.
    for ts, zs in sorted(groups.items(), key=lambda kv: -len(kv[1])):
        pick = zs[0]
        # Prefer a zone that also has leap seconds, to exercise that path.
        for z in zs:
            if leapcnt(os.path.join(ZONEINFO, z)) > 0:
                pick = z
                break
        if pick not in seen:
            picks.append(pick)
            seen.add(pick)

    # Ensure at least one no-footer (fixed-offset) zone is present. HST is a
    # fixed-offset zone with no DST; add it if the form pass missed it.
    if "HST" not in seen and os.path.exists(os.path.join(ZONEINFO, "HST")):
        picks.append("HST")
        seen.add("HST")

    for z in sorted(picks):
        print(z)


if __name__ == "__main__":
    main()