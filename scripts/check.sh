#!/usr/bin/env bash
# Checks format and lint. `scripts/check.sh --fix` puts the format right.
set -euo pipefail
cd "$(dirname "$0")/.."

toolkit="gdtoolkit==4.5.0"
code=(addons/4x_client samples tests)
if [[ "${1:-}" == "--fix" ]]; then
    uvx --from "$toolkit" gdformat "${code[@]}"
else
    uvx --from "$toolkit" gdformat --check "${code[@]}"
fi
uvx --from "$toolkit" gdlint "${code[@]}"
