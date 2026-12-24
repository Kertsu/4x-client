#!/usr/bin/env bash
# Gets 4x-engine at the one commit that this version of the add-on is made for, and builds it.
#
#     scripts/get_engine.sh <new folder>
#
# Choose a folder outside this project, or Godot imports what is in it. It needs Node 24.16 or newer
# and pnpm.
set -euo pipefail

commit=ec6c3050b75118374c258499c6a7f6f317b58dbe
folder=${1:?the new folder is missing}

if [[ -e "$folder" ]]; then
    echo "$folder is there already. Choose a new folder." >&2
    exit 1
fi

git init --quiet "$folder"
cd "$folder"
git fetch --quiet --depth 1 https://github.com/Kertsu/4x-engine "$commit"
git -c advice.detachedHead=false checkout --quiet FETCH_HEAD

pnpm install --frozen-lockfile
pnpm build
