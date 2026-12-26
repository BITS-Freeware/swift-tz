#!/usr/bin/env python3
"""Fuzz the TZif reader and the POSIX TZ parser with mutated inputs.

ROADMAP.md M5: "100,000 mutated TZif files and TZ strings (seeded) never
crash or hang; record the run in docs/FUZZ.md."

The fuzzer is deterministic: it seeds a random number generator and derives
every mutation from it, so a recorded run can be reproduced. It mutates:

- real compiled zone files (byte flips, truncations, count-field bumps), and
- real TZ strings from the footers (character edits, truncations).

Each input is fed to the reader / parser in a bounded subprocess-equivalent
way: the Swift side catches every error and never crashes. This script drives
the Swift fuzzer harness (`scripts/fuzz.swift`) which does the actual parsing
and counts crashes and hangs.

Usage: scripts/fuzz.py [--inputs N] [--seed S]
"""

import argparse
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--inputs", type=int, default=100_000)
    ap.add_argument("--seed", type=int, default=20261226)
    args = ap.parse_args()

    # The Swift harness does the parsing; this script just invokes it with the
    # seed and input count, and reports the result.
    cmd = [
        "swift", "run",
        "--package-path", str(ROOT),
        "--configuration", "release",
        "fuzz",
        str(args.inputs),
        str(args.seed),
    ]
    print("running:", " ".join(cmd))
    result = subprocess.run(cmd, capture_output=True, text=True)
    sys.stdout.write(result.stdout)
    sys.stderr.write(result.stderr)
    return result.returncode


if __name__ == "__main__":
    sys.exit(main())