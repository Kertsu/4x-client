#!/usr/bin/env bash
# Opens a sample: the base screen, or the one named first.
#
#     scripts/sample.sh [map_screen | profile_screen]
#
# It starts on the fake server, so nothing else has to run. GODOT is the Godot program to use.
set -euo pipefail
cd "$(dirname "$0")/.."

godot="${GODOT:-godot}"
import=$("$godot" --headless --path . --import 2>&1) || { echo "$import" >&2; exit 1; }

if [[ -n "${1:-}" && -d "samples/$1" ]]; then
    set -- "res://samples/$1/$1.tscn" "${@:2}"
fi
exec "$godot" --path . "$@"
