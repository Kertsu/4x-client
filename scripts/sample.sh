#!/usr/bin/env bash
# Opens the sample. It starts on the fake server, so nothing else has to run. GODOT is the Godot
# program to use.
set -euo pipefail
cd "$(dirname "$0")/.."

godot="${GODOT:-godot}"
import=$("$godot" --headless --path . --import 2>&1) || { echo "$import" >&2; exit 1; }
exec "$godot" --path . "$@"
