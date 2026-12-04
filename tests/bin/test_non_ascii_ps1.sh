#!/bin/bash
# bin/check's "non-ASCII in PowerShell scripts" rule against throwaway
# trees: a .ps1 holding a non-ASCII byte fails, CRLF line ends included,
# and an ASCII one or a non-ASCII file of another kind passes. Prints each
# failed case and nothing on success, so bin/check can run it.
#
#   tests/bin/test_non_ascii_ps1.sh
#
# bin/check name: non ascii ps1 test

cd "$(dirname "$(readlink -f "$0")")/../.." || exit 1
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
. tests/bin/lib.sh

name="non-ASCII in PowerShell scripts"

# case_ <pass|fail> <case> <file> <printf format>: a tree whose <file>
# holds what the format prints, kept to escapes so this file stays ASCII.
case_() {
    local want="$1" tree="$scratch/$2" file="$3" format="$4"
    mkdir -p "$(dirname "$tree/$file")"
    # shellcheck disable=SC2059
    printf "$format" > "$tree/$file"
    git init -q "$tree"
    git -C "$tree" add -A
    expect "$want" "$tree" "$name"
}

case_ fail accent bin/setup.ps1 'Write-Host "caf\xc3\xa9"\n'
case_ fail crlf bin/setup.ps1 'Write-Host "ok"\r\nWrite-Host "\xe2\x80\x94"\r\n'
case_ fail nested tools/win/run.ps1 '# \xe2\x80\x9cquoted\xe2\x80\x9d\n'
case_ pass ascii bin/setup.ps1 'Write-Host "cafe"\r\n'
case_ pass other-kind bin/notes.md 'caf\xc3\xa9\n'
