#!/bin/bash
# bin/check's core.hooksPath check against throwaway repos: unset, as in
# CI, and .githooks pass; an absolute path fails, naming the fix. Prints
# each failed case and nothing on success, so bin/check can run it.
#
#   tests/bin/test_hooks_path.sh
#
# bin/check name: hooks path test

cd "$(dirname "$(readlink -f "$0")")/../.." || exit 1
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
. tests/bin/lib.sh

name="core.hooksPath is .githooks"

git init -q "$scratch/unset"
expect pass "$scratch/unset" "$name"

git init -q "$scratch/relative"
git -C "$scratch/relative" config core.hooksPath .githooks
expect pass "$scratch/relative" "$name"

git init -q "$scratch/absolute"
git -C "$scratch/absolute" config core.hooksPath "$scratch/absolute/.githooks"
expect fail "$scratch/absolute" "$name"
out="$(bin/check --tree "$scratch/absolute" "$name" 2>&1)"
grep -qF "run: git config core.hooksPath .githooks" <<< "$out" ||
    echo "absolute: the failure doesn't name the fix: $out"
