#!/bin/sh
# check.sh — the same checks CI runs. Must pass before every push.
set -eu
cd "$(dirname "$0")/.."

# 1. The compiled data and fixtures must match what build-data.sh produces.
scripts/build-data.sh --check

# 2. The test suite, with a time limit.
TEST_TIMEOUT="${TEST_TIMEOUT:-600}"
python3 scripts/run-bounded.py "$TEST_TIMEOUT" swift test