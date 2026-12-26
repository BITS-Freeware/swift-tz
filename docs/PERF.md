# Performance record

ROADMAP.md M5: "A benchmark converts 10 million random instants and local
times across all zones, records release-mode throughput in `docs/PERF.md`."

## The run

- Date: 2026-12-26
- Command: `python3 scripts/run-bounded.py 400 swift run -c release bench`
- Build: release (`swift build -c release`)
- Zones: 598 (the 2026f default build)
- Seed: 0xB3AC1 (deterministic — the same seed reproduces the run)

| conversion | ops | time | throughput |
| --- | --- | --- | --- |
| UTC → local (`Zone.localTime`) | 10,000,000 | 0.752 s | 13,304,188 /s |
| local → UTC (`Zone.resolve`) | 10,000,000 | 0.920 s | 10,871,786 /s |

Both conversions run across all 598 zones at random instants / local times.
The UTC-to-local path is a binary search over the transition table plus a
type lookup; the local-to-UTC path searches the transition table and the
footer rules, so it does more work per call.

## Reproducing

```sh
swift build -c release
python3 scripts/run-bounded.py 400 swift run -c release bench
```

The numbers are machine-dependent; the command and seed make the run
reproducible on the same hardware.