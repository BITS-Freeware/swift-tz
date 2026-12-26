#!/usr/bin/env python3
"""Compact a `zdump -v` output into one line per transition.

Input line (zdump -v):
  <path>  Www Mmm D hh:mm:ss YYYY UT = Www Mmm D hh:mm:ss YYYY ABBR isdst=D gmtoff=OFF
Lines zdump cannot render (out of its 32-bit year range, "(gmtime failed)")
are dropped. Output line:
  <YYYY>-<MM>-<DD>T<hh>:<mm>:<ss> <gmtoff> <isdst> <ABBR>

The UTC instant is the wall time before "UT". The harness parses it into an
epoch (it knows the proleptic Gregorian calendar).
"""

import sys

MONTHS = {m: i + 1 for i, m in enumerate(
    ["Jan", "Feb", "Mar", "Apr", "May", "Jun",
     "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"])}


def main() -> int:
    for line in sys.stdin:
        if "gmtime failed" in line or "localtime failed" in line:
            continue
        parts = line.split()
        if "UT" not in parts:
            continue
        ut = parts.index("UT")
        # UTC wall time is the 6 fields before "UT": Www Mmm D hh:mm:ss YYYY
        if ut < 6:
            continue
        www, mmm, dd, hm, yyyy = parts[ut - 5], parts[ut - 4], parts[ut - 3], parts[ut - 2], parts[ut - 1]
        mon = MONTHS.get(mmm)
        if mon is None:
            continue
        try:
            hh, mi, ss = hm.split(":")
            day = int(dd)
            year = int(yyyy)
        except ValueError:
            continue
        # zdump renders years outside its 32-bit range as garbage (e.g.
        # "-2147481748"); drop anything outside a sane range.
        if year < 1 or year > 9999:
            continue
        off = dst = abbr = ""
        for j in range(ut, len(parts)):
            if parts[j].startswith("gmtoff="):
                off = parts[j][len("gmtoff="):]
            elif parts[j].startswith("isdst="):
                dst = parts[j][len("isdst="):]
        for j in range(ut, len(parts)):
            if parts[j].startswith("isdst="):
                abbr = parts[j - 1]
                break
        print(f"{year:04d}-{mon:02d}-{day:02d}T{hh}:{mi}:{ss} {off} {dst} {abbr}")
    return 0


if __name__ == "__main__":
    sys.exit(main())