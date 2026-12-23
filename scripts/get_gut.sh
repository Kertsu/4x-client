#!/usr/bin/env bash
# Gets GUT, the test framework, at the one version the tests are written for. It isn't part of this
# repository: it lands in addons/gut, which git ignores.
set -euo pipefail
cd "$(dirname "$0")/.."

version=v9.7.1
commit=aeb5d4f3f7f0a6c9b5e178876d6c99b791fda605

if [[ "$(cat addons/gut/.commit 2>/dev/null)" == "$commit" ]]; then
    exit 0
fi

download=$(mktemp -d)
trap 'rm -rf "$download"' EXIT
git -c advice.detachedHead=false clone --quiet --depth 1 --branch "$version" \
    https://github.com/bitwes/Gut "$download/gut"

# A tag can be moved; a commit can't.
found=$(git -C "$download/gut" rev-parse HEAD)
if [[ "$found" != "$commit" ]]; then
    echo "GUT $version is commit $found, not $commit as expected." >&2
    exit 1
fi

rm -rf addons/gut
mv "$download/gut/addons/gut" addons/gut
echo "$commit" > addons/gut/.commit
