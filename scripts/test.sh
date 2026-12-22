#!/usr/bin/env bash
# Runs every test, without a window. Options go to GUT, such as -gselect=test_courier.gd for one
# file. GODOT is the Godot program to use.
set -euo pipefail
cd "$(dirname "$0")/.."

godot="${GODOT:-godot}"
scripts/get_gut.sh
import=$("$godot" --headless --path . --import 2>&1) || { echo "$import" >&2; exit 1; }

output=$(mktemp)
trap 'rm -f "$output"' EXIT
"$godot" --headless --path . --script addons/gut/gut_cmdln.gd "$@" 2>&1 | tee "$output"

# GUT leaves out a test file it can't load, and still says that all is well.
if grep -q "Failed to load script\|Ignoring script" "$output"; then
    echo "Some scripts could not be loaded, so not every test ran. The first error says why." >&2
    exit 1
fi
