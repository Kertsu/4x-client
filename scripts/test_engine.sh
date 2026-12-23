#!/usr/bin/env bash
# Plays the scenarios on the real engine, to see that the fake server still answers like it.
#
#     scripts/test_engine.sh <4x-engine folder> [--record] [options for GUT]
#
# The folder needs a build of the version to compare with: pnpm install && pnpm build. The database
# runs in Docker. --record, right after the folder, writes down what the engine answers, and
# scripts/test.sh holds the fake server to that. Options go to GUT, such as -gselect=test_items.gd
# for one subject.
set -euo pipefail
source "$(dirname "$0")/engine.sh"

find_engine "${1:-}"
shift
if [[ "${1:-}" == "--record" ]]; then
    export FOUR_X_RECORD=1
    shift
fi
start_database

cd "$(dirname "$0")/.."
node tests/scenarios/run_on_engine.mjs "$engine" scripts/test.sh -gdir=res://tests/scenarios "$@"
