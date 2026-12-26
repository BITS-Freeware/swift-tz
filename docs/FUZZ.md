# Fuzz run record

ROADMAP.md M5: "100,000 mutated TZif files and TZ strings (seeded) never
crash or hang; record the run in `docs/FUZZ.md`."

## The run

- Date: 2026-12-26
- Command: `python3 scripts/run-bounded.py 590 swift run -c release fuzz 100000 20261226`
- Seed: 20261226 (deterministic — the same seed reproduces the run)
- Inputs: 100,000 (mutated compiled zone files and mutated footer TZ strings,
  alternating)
- Result: **52,419 parsed, 47,581 rejected, 0 crashes, 0 hangs**

The fuzzer (`Sources/fuzz/fuzz.swift`, driven by `scripts/fuzz.py`) mutates
real zone files (byte flips, truncations) and real TZ strings (character
edits, insertions, deletions, truncations), and feeds each to `TZifReader`
and `POSTZParser`. Every input is caught: the reader throws `TZifError` on
bad data and the parser returns nil, so a crash or a hang would be a library
bug. None occurred.

The run completes well inside the 590-second bound (the release build takes
~14 s to compile; the 100,000 inputs parse in seconds).

## Reproducing

```sh
python3 scripts/run-bounded.py 590 swift run -c release fuzz 100000 20261226
```

Change the seed for a different run; the seed makes it deterministic.