#!/bin/bash
# bin/check's stale-account rule against throwaway site trees. Each tree
# is checked by bin/check --tree. The
# rule fails any mention of the stale patricktung-unsw account or the old
# ares-pages repo, except a digest map line in lib/katana.sh, or a
# workflow's library copy of it, naming that account's own container,
# which a workflow author's pull request pins until the review batch
# copies it (#201): exactly the lines bin/digest-map entries --authors
# lists (#282), whose grammar is tests/bin/test_digest_map_tool.sh's. Prints
# each failed case and
# nothing on success, so bin/check can run it.
#
#   tests/bin/test_stale_account.sh
#
# bin/check name: stale account test

cd "$(dirname "$(readlink -f "$0")")/../.." || exit 1
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
. tests/bin/lib.sh
. tests/bin/tables.sh

name="stale account or old repo"
hex=$(printf 'c%.0s' {1..64})

author="ghcr.io/patricktung-unsw/iris-env@sha256:$hex"

# case <pass|fail> <name> <file> <line>: the rule over a site tree, with
# lib/katana.sh and bin/digest-map, whose <file> ends with <line>; a
# failure must name <file>.
case_() {
    local tree="$scratch/$2"
    tree_ "$tree"
    mkdir -p "$(dirname "$tree/$3")"
    printf '%s\n' "$4" >> "$tree/$3"
    verdict "$@"
}

# map_case <pass|fail> <name> <file> <value> [<sed script>]: the rule over
# a site tree whose <file>, lib/katana.sh or a library copy of it, has a
# digest map entry [seg/2]=<value>, then <sed script> run over <file>.
map_case() {
    local tree="$scratch/$2"
    tree_ "$tree"
    mkdir -p "$(dirname "$tree/$3")"
    [ -f "$tree/$3" ] || katana_copy "$tree/$3"
    digest_map_add "$tree/$3" "seg/2=$4" || return
    [ -z "${5-}" ] || sed -i "$5" "$tree/$3"
    verdict "$@"
}

# tree_ <tree>: a site tree with a copy of lib/katana.sh.
tree_() {
    site_tree "$1" seg:ct-lab:active
    mkdir -p "$1/lib"
    katana_copy "$1/lib/katana.sh"
}

# verdict <pass|fail> <name> <file>: the rule's verdict on <name>'s tree is
# <pass|fail>, and a failure names <file>.
verdict() {
    local want="$1" tree="$scratch/$2" out
    git -C "$tree" add -A
    out="$(expect "$want" "$tree" "$name")"
    [ -z "$out" ] || { echo "$out"; return; }
    [ "$want" = fail ] || return 0
    out="$(bin/check --tree "$tree" "$name" 2>&1)"
    grep -qF -- "./$3:" <<< "$out" || { echo "$2: doesn't name $3"; echo "$out" | sed 's/^/  /'; }
}

# The exemption is exactly the lines bin/digest-map entries --authors
# lists, by file and line: an author's entry in lib/katana.sh or a library
# copy, a CRLF one included, passes.
map_case pass author-pin lib/katana.sh "$author"
map_case pass author-pin-copy workflows/seg/lib/katana.sh "$author"
map_case pass author-pin-crlf workflows/seg/lib/katana.sh "$author" 's/$/\r/'
case_ fail page workflows/seg/index.html '<a href="https://github.com/patricktung-unsw/iris">'
case_ fail old-repo README.md 'https://github.com/unsw-restech/ares-pages'
# The same line outside a map, a value the tool says is no author's
# container, and a line the tool refuses still fail.
case_ fail pin-elsewhere bin/notes.sh "    [seg/2]=$author"
map_case fail short-digest lib/katana.sh "ghcr.io/patricktung-unsw/iris-env@sha256:abc"
map_case fail comment-after lib/katana.sh "$author" 's|^\(    \[seg/2\]=.*\)$|\1  # see patricktung-unsw|'
case_ fail comment lib/katana.sh "# patricktung-unsw's container"
# .claude/ holds the harness's worktrees, old checkouts gitignored here,
# whose own copies of bin/check name the account; the rule skips it.
case_ pass harness-worktree .claude/worktrees/x/bin/check "grep -rn 'patricktung-unsw' ."
