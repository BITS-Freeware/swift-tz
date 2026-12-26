#!/bin/sh
# check.sh — the same checks CI runs. Must pass before every push.
set -eu
cd "$(dirname "$0")/.."

# 1. The compiled data and fixtures must match what build-data.sh produces.
scripts/build-data.sh --check

# 2. The test suite, with a time limit.
TEST_TIMEOUT="${TEST_TIMEOUT:-600}"
python3 scripts/run-bounded.py "$TEST_TIMEOUT" swift test

# 3. Quick-mode benchmark (ROADMAP.md M5: "runs in quick mode in
# scripts/check.sh"). A short run that exercises the conversion path and
# prints throughput; the full 10M-op record is in docs/PERF.md.
if [ "${SKIP_BENCH:-0}" != "1" ]; then
    python3 scripts/run-bounded.py 120 swift run -c release bench quick
fi