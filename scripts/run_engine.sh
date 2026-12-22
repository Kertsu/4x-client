#!/usr/bin/env bash
# Runs the real engine for the sample, until Ctrl+C. It starts empty every time.
#
#     scripts/run_engine.sh <4x-engine folder> [content pack folder]
#
# The folder needs a build: pnpm install && pnpm build. The database runs in Docker. PORT is where
# the engine listens, 3000 by default.
set -euo pipefail
source "$(dirname "$0")/engine.sh"

find_engine "${1:-}"
pack=$(cd "${2:-$(dirname "$0")/../samples/base_screen/pack}" && pwd)
start_database

echo "The engine listens on http://localhost:${PORT:-3000}. Ctrl+C ends it."
# Signs the players' tokens. A new one every time will do, because the players are new too.
AUTH_SECRET=$(openssl rand -base64 32)
export AUTH_SECRET
CONTENT_PACK="$pack" node "$engine/modules/bootstrap/dist/index.js"
