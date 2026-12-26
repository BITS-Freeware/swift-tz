#!/usr/bin/env python3
"""Extract the RFC 9636 Appendix B example TZif files into binary files.

The RFC's examples are annotated hexadecimal dumps in table form:

    | 000    | 54 5a 69 66 | magic            | "TZif"                 |
    +--------+-------------+------------------+------------------------+
    | 004    | 00          | version          | 0 (1)                  |

Each data row has a file offset (decimal), a run of hex octets, a record
name, and a field value. Two wrinkles the extractor must handle:

- The tables come in two widths: the wide B.1/B.2/B.3 tables put spaces
  around every cell ("| 036    | 00 00 00 01 |"), the narrow B.4/B.5
  tables do not ("|036   |00 00 00 01|").
- For an 8-octet field (a version 2+ transition time or leap-second
  occurrence), the hex column shows only the HIGH 4 octets and the field
  value column carries the full value. The extractor reconstructs those
  fields from the value column.

Usage: scripts/extract-rfc-examples.py RFC.TXT OUTDIR
"""

import re
import struct
import sys
from pathlib import Path

# A data row: | offset | hex octets | record name | field value |
# The tables come in two widths (spaced and unspaced); allow both.
ROW = re.compile(
    r"^\|\s*([0-9a-fA-F]{3,})\s*\|\s*((?:[0-9a-fA-F]{2}\s*)+?)\s*\|\s*([^|]*?)\s*\|\s*([^|]*?)\s*\|"
)

# Field names whose value is a full 8-octet integer in a version 2+ block.
# (In a version 1 block these are 4 octets and the hex column is complete.)
EIGHT_BYTE_FIELDS = {"trans time", "occurrence"}


def quoted_string(value: str) -> str | None:
    """Extract the text inside a "..." field value, or None if not quoted."""
    v = value.strip()
    if v.startswith('"') and v.endswith('"') and len(v) >= 2:
        return v[1:-1]
    return None


def full_value(label: str, value: str) -> int | None:
    """Parse the field value column into an integer, or None if not a number."""
    v = value.strip()
    # Drop a parenthetical like "(-10:31:26)" or "(1)".
    v = v.split("(")[0].strip()
    # Drop a trailing quote-annotated string like "\"TZif\"".
    if v.startswith('"'):
        return None
    try:
        return int(v, 0)
    except ValueError:
        return None


def main() -> int:
    if len(sys.argv) != 3:
        print(__doc__, file=sys.stderr)
        return 2
    rfc_path, out_dir = Path(sys.argv[1]), Path(sys.argv[2])
    text = rfc_path.read_text(errors="replace")

    # Split into the B.1 .. B.5 example sections. re.split with one capture
    # group returns [preamble, num1, body1, num2, body2, ...].
    sections = re.split(r"^B\.(\d)\.\s", text, flags=re.MULTILINE)
    examples: dict[str, list[int]] = {}
    for i in range(1, len(sections) - 1, 2):
        num = sections[i]
        body = sections[i + 1]
        # Stop at the next appendix or section heading.
        body = re.split(r"^(?:B\.\d|Appendix C|\d+\.\s)", body, flags=re.MULTILINE)[0]

        # First pass: find where the version 2+ block starts (the second
        # "TZif" magic), so we know which fields are 8 octets.
        v2_start = None
        octets: dict[int, int] = {}
        rows: list[tuple[int, list[int], str, str]] = []
        for line in body.splitlines():
            m = ROW.match(line.strip())
            if not m:
                continue
            offset = int(m.group(1), 10)  # decimal byte offset
            hexbytes = [int(hb, 16) for hb in m.group(2).split()]
            label = m.group(3).strip()
            value = m.group(4).strip()
            rows.append((offset, hexbytes, label, value))
            if label == "magic" and offset > 0:
                v2_start = offset

        for offset, hexbytes, label, value in rows:
            field = label.split("[")[0].strip()
            in_v2 = v2_start is not None and offset >= v2_start
            if field == "TZ string":
                # The TZ string is variable length; the hex column shows only
                # part of it. Write the full quoted value.
                s = quoted_string(value)
                if s is not None:
                    for k, b in enumerate(s.encode("ascii")):
                        octets[offset + k] = b
                    continue
            if field in EIGHT_BYTE_FIELDS and in_v2:
                # 8-octet field: the hex column shows only the high 4 octets;
                # reconstruct the full value from the value column.
                full = full_value(label, value)
                if full is not None:
                    packed = struct.pack(">q", full)
                    for k, b in enumerate(packed):
                        octets[offset + k] = b
                    continue
            # 4-octet field (or an unrecognised one): use the hex column.
            for k, hb in enumerate(hexbytes):
                octets[offset + k] = hb

        if not octets:
            continue
        data = bytearray()
        for off in range(max(octets) + 1):
            data.append(octets.get(off, 0))
        examples[f"rfc9636-B{num}"] = list(data)

    out_dir.mkdir(parents=True, exist_ok=True)
    for name, data in examples.items():
        (out_dir / f"{name}.tzif").write_bytes(bytes(data))
        print(f"{name}: {len(data)} bytes")
    return 0


if __name__ == "__main__":
    sys.exit(main())