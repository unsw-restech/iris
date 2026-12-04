#!/bin/bash
# bin/check-passed and the push hook's use of it, in a throwaway repo with
# no bin/katana-test, so the hook's Katana part skips itself. Prints each
# failed case and nothing on success, so bin/check can run it.
#
#   tests/bin/test_check_passed.sh
#
# bin/check name: check-passed test

cd "$(dirname "$(readlink -f "$0")")/../.." || exit 1
fake="$(mktemp -d)"
trap 'rm -rf "$fake"' EXIT
. tests/bin/tables.sh

repo="$fake/repo"
mkdir -p "$repo/bin" "$repo/.githooks" "$repo/lib"
cp bin/check-passed bin/tracked-tree bin/digest-map "$repo/bin/"
cp .githooks/pre-push "$repo/.githooks/"
# The hook reads each pushed map through bin/digest-map, which refuses a
# commit with none, so every commit holds one: the fixture's own, never the
# branch's, whose map may name an author's container, as each author's pull
# request does.
a64=$(printf 'a%.0s' {1..64})
katana_copy "$repo/lib/katana.sh"
digest_map "$repo/lib/katana.sh" "ct/1=sha256:$a64" || exit 1
echo one > "$repo/a.txt"
git -C "$repo" init -q -b main
git -C "$repo" add -A
commit() { git -C "$repo" -c user.name=t -c user.email=t@t commit -q "$@"; }
commit -m fixture
# Records the tree as bin/check does: taken at the start, recorded at the end.
record() { "$repo/bin/check-passed" --record "$("$repo/bin/tracked-tree")"; }
passed() { "$repo/bin/check-passed" "$1"; }
fail() { echo "check-passed $1"; }

# Nothing recorded: no commit has passed.
passed HEAD && fail "HEAD passed with nothing recorded"
passed no-such-commit; [ $? = 2 ] || fail "an unknown commit: exit not 2"

# A clean tree records HEAD's tree.
record || fail "--record on a clean tree: exit $?"
passed HEAD || fail "HEAD didn't pass after recording it clean"

# An edit during the run: the tree taken at the start isn't the files any
# more, so nothing is recorded, and --record needs that tree.
start="$("$repo/bin/tracked-tree")"
echo during > "$repo/a.txt"
"$repo/bin/check-passed" --record "$start" 2> /dev/null && fail "--record: exit 0 after an edit during the run"
git -C "$repo" -c user.name=t -c user.email=t@t commit -qam during
passed HEAD && fail "an edit made during the run passed"
git -C "$repo" reset -q --hard HEAD~
"$repo/bin/check-passed" --record 2> /dev/null; [ $? = 2 ] || fail "--record with no tree: exit not 2"

# A pass before committing covers the commit holding those edits, a new
# git add -N file included, and leaves the real index alone.
echo two > "$repo/a.txt"
echo new > "$repo/b.txt"
git -C "$repo" add -N b.txt
before="$(git -C "$repo" status --porcelain)"
record || fail "--record with edits and a git add -N file: exit $?"
[ "$(git -C "$repo" status --porcelain)" = "$before" ] || fail "--record changed the index"
git -C "$repo" add -A
commit -m edits
passed HEAD || fail "the commit holding the recorded edits didn't pass"
passed HEAD~ || fail "an earlier recorded commit stopped passing"

# A commit holding only some of the recorded edits, or a later edit, didn't pass.
echo three > "$repo/a.txt"
echo three > "$repo/b.txt"
record
git -C "$repo" add a.txt
commit -m "half the edits"
passed HEAD && fail "a commit holding half the recorded edits passed"
git -C "$repo" checkout -q b.txt

# A branch merged with a newer main is a tree neither side passed as.
git -C "$repo" switch -q -c side
echo side > "$repo/c.txt"; git -C "$repo" add c.txt; commit -m side
record
git -C "$repo" switch -q main
echo main > "$repo/d.txt"; git -C "$repo" add d.txt; commit -m main
record
git -C "$repo" switch -q side
git -C "$repo" -c user.name=t -c user.email=t@t merge -q -m merge main
passed HEAD && fail "a merge with a newer main passed, though only each side was checked"
passed HEAD^1 || fail "the branch before the merge didn't pass"
merged="$(git -C "$repo" rev-parse HEAD)"

# A worktree's pass counts in the main clone: they share the record.
git -C "$repo" worktree add -q "$fake/wt" "$merged" 2> /dev/null
"$fake/wt/bin/check-passed" --record "$("$fake/wt/bin/tracked-tree")" || fail "--record in a worktree: exit $?"
passed "$merged" || fail "a worktree's pass didn't count in the main clone"

# The push hook: a push to main needs a pass of that commit, or
# IRIS_UNCHECKED; any other push, or a delete, goes through.
zero=0000000000000000000000000000000000000000
push() { # push <remote ref> <local sha> <remote sha>
    (cd "$repo" && echo "refs/heads/x $2 $1 $3" | .githooks/pre-push origin url 2>&1)
}
echo late > "$repo/a.txt"; git -C "$repo" add a.txt; commit -m "unchecked"
head="$(git -C "$repo" rev-parse HEAD)"
out="$(push refs/heads/main "$head" "$merged")" && fail "pre-push: let an unchecked commit to main through"
grep -qF "${head:0:7}" <<< "$out" || { fail "pre-push: refusal doesn't name the commit:"; echo "$out" | sed 's/^/  /'; }
push refs/heads/main "$head" "$zero" > /dev/null && fail "pre-push: let an unchecked commit through as main's first"
push refs/heads/side "$head" "$merged" > /dev/null || fail "pre-push: refused a push to a branch other than main"
push refs/heads/main "$zero" "$merged" > /dev/null || fail "pre-push: refused deleting a ref"
out="$(IRIS_UNCHECKED="CI only" push refs/heads/main "$head" "$merged")" || fail "pre-push: refused with IRIS_UNCHECKED set"
grep -qF "CI only" <<< "$out" || fail "pre-push: didn't repeat IRIS_UNCHECKED's reason"
push refs/heads/main "$merged" "$zero" > /dev/null || fail "pre-push: refused a commit a full pass checked"

# A digest map line naming a workflow author's container never reaches
# main, in lib/katana.sh or a workflow's library copy of it (#256), even
# checked and with IRIS_UNCHECKED set: the review batch copies it and pins
# its digest alone first. A branch may carry one, as a PR does. The hook
# asks bin/digest-map entries --authors about the pushed commit, which
# finds the copies and decides what an author's container is; its own
# test covers both, so here the hook only reports its answer, naming the
# copy and the version, or its refusal.
# copy_line <value>: workflows/seg/lib/katana.sh, with a ct/2 line of
# <value> in its digest map, committed beside a lib/katana.sh with none.
# Both maps are the fixture's own, as the first commit's is.
copy_line() {
    katana_copy "$repo/lib/katana.sh"
    digest_map "$repo/lib/katana.sh" "ct/1=sha256:$a64" || exit 1
    mkdir -p "$repo/workflows/seg/lib"
    katana_copy "$repo/workflows/seg/lib/katana.sh"
    digest_map "$repo/workflows/seg/lib/katana.sh" "ct/1=sha256:$a64" "ct/2=$1" || exit 1
    git -C "$repo" add lib workflows; commit -m "seg's copy has ct/2 as $1"
    record
}
copy_line "ghcr.io/alice-lab/iris-env@sha256:$a64"
out="$(IRIS_UNCHECKED="CI only" push refs/heads/main "$(git -C "$repo" rev-parse HEAD)" "$merged")" &&
    fail "pre-push: let an author's container line in a library copy to main"
grep -qF "workflows/seg/lib/katana.sh" <<< "$out" && grep -qF "ct/2" <<< "$out" ||
    { fail "pre-push: refusal doesn't name the copy and the version:"; echo "$out" | sed 's/^/  /'; }
push refs/heads/side "$(git -C "$repo" rev-parse HEAD)" "$merged" > /dev/null ||
    fail "pre-push: refused an author's container line in a library copy on a branch"
copy_line "sha256:$a64"
out="$(push refs/heads/main "$(git -C "$repo" rev-parse HEAD)" "$merged")" ||
    { fail "pre-push: refused a library copy with the digest alone:"; echo "$out" | sed 's/^/  /'; }

# Tables the tool refuses are never taken as naming no author's container:
# here a library copy's lab table line bash would read otherwise, refused
# even checked and with IRIS_UNCHECKED set, with the tool's message naming
# the copy, the commit and the line. A branch still takes it. The copy is
# copy_line's last, with the digest alone.
lab_table "$repo/workflows/seg/lib/katana.sh" "ct-lab=ct/1" || exit 1
sed -i 's|^    \[ct-lab\]=ct/1$|&  # mine|' "$repo/workflows/seg/lib/katana.sh"
git -C "$repo" add workflows; commit -m "seg's copy has a lab table line with a trailing comment"
record
bad="$(git -C "$repo" rev-parse HEAD)"
out="$(IRIS_UNCHECKED="CI only" push refs/heads/main "$bad" "$merged")" &&
    fail "pre-push: let a library copy with a lab table line the tool refuses to main"
grep -qF "digest-map: workflows/seg/lib/katana.sh at ${bad:0:12} line" <<< "$out" && grep -qF "lab table" <<< "$out" ||
    { fail "pre-push: refusal of a table the tool refuses doesn't give the tool's message:"; echo "$out" | sed 's/^/  /'; }
push refs/heads/side "$bad" "$merged" > /dev/null || fail "pre-push: refused a library copy the tool refuses on a branch"

# A clone with no digest map tool can't check a map, so a push to main is
# refused, even of a map naming no author's container.
copy_line "sha256:$a64"
rm "$repo/bin/digest-map"
out="$(IRIS_UNCHECKED="CI only" push refs/heads/main "$(git -C "$repo" rev-parse HEAD)" "$merged")" &&
    fail "pre-push: let a push to main through from a clone with no bin/digest-map"
grep -qF "bin/digest-map" <<< "$out" ||
    { fail "pre-push: refusal with no digest map tool doesn't name it:"; echo "$out" | sed 's/^/  /'; }
push refs/heads/side "$(git -C "$repo" rev-parse HEAD)" "$merged" > /dev/null ||
    fail "pre-push: refused a push to a branch from a clone with no bin/digest-map"
git -C "$repo" checkout -q bin/digest-map
