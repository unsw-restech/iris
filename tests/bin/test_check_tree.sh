#!/bin/bash
# bin/check --tree <dir> [<text>], which runs the rules over <dir> rather
# than the clone, and the concern files bin/check sources from
# bin/check.d/: a scratch clone's concern rules run, are selected and fail
# as a rule in bin/check does, site.sh is sourced before the others, and
# --tree reads the tree it names, not the clone. The clone's rules over a
# tree holding no tools call the clone's, which read the tree; and a full
# --tree run skips the slow checks and the tests/bin tests and records no
# pass. Prints each failed case and nothing on success, so bin/check can
# run it.
#
#   tests/bin/test_check_tree.sh
#
# bin/check name: check tree test

cd "$(dirname "$(readlink -f "$0")")/../.." || exit 1
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
. tests/bin/lib.sh
. tests/bin/tables.sh

fail() { echo "check --tree $case: $*"; }

# A scratch clone holding bin/check and three concern files. site.sh
# defines probe_found, which a.sh's rule calls as a.sh registers it, so
# a.sh sourced before site.sh, as its name sorts, fails; a.sh and z.sh
# register a rule each, which fails where the current folder holds
# probe-fail.
clone="$scratch/clone"
mkdir -p "$clone/bin/check.d"
cp bin/check "$clone/bin/"
printf '%s\n' 'probe_found() { [ ! -e probe-fail ] || echo "probe-fail: found in $PWD"; }' > "$clone/bin/check.d/site.sh"
printf '%s\n' 'check "probe rule" probe_found' > "$clone/bin/check.d/a.sh"
printf '%s\n' 'check "probe rule, later" probe_found' > "$clone/bin/check.d/z.sh"
tree="$scratch/tree"
mkdir -p "$tree"
git init -q "$tree"
# run <arg>...: the scratch clone's bin/check from $scratch, its output to
# $out and its exit status to $code.
run() { out="$(cd "$scratch" && "$clone/bin/check" "$@" 2>&1)"; code=$?; }
has() { grep -qxF -- "$1" <<< "$out" || fail "no line '$1': $out"; }
lacks() { ! grep -qxF -- "$1" <<< "$out" || fail "a line '$1': $out"; }

case="concern rules over a clean tree"
run --tree "$tree" "probe rule"
[ "$code" = 0 ] || fail "exit $code: $out"
[ "$(tail -n1 <<< "$out")" = "Checks matching 'probe rule' passed (2 run)." ] || fail "last line: $(tail -n1 <<< "$out")"

case="a failing concern rule"
touch "$tree/probe-fail"
run --tree "$tree" "probe rule"
[ "$code" = 1 ] || fail "exit $code, not 1: $out"
has "FAIL: probe rule"
has "FAIL: probe rule, later"
has "  probe-fail: found in $tree"
[ "$(tail -n1 <<< "$out")" = "FAILED: probe rule | probe rule, later" ] || fail "last line: $(tail -n1 <<< "$out")"

case="a concern rule selected by its name"
run --tree "$tree" "later"
[ "$code" = 1 ] || fail "exit $code, not 1: $out"
has "FAIL: probe rule, later"
lacks "FAIL: probe rule"

case="a relative tree"
run --tree tree "probe rule"
[ "$code" = 1 ] || fail "exit $code, not 1: $out"
has "  probe-fail: found in $tree"

case="the tree, not the clone"
rm "$tree/probe-fail"
touch "$clone/probe-fail"
run --tree "$tree" "probe rule"
[ "$code" = 0 ] || fail "read the clone: $out"
run "probe rule"
[ "$code" = 1 ] || fail "without --tree, didn't read the clone: exit $code: $out"
has "  probe-fail: found in $clone"
rm "$clone/probe-fail"

case="usage"
run --tree
[ "$code" = 2 ] || fail "no folder: exit $code, not 2"
run --tree "$scratch/nowhere" "probe rule"
[ "$code" = 2 ] || fail "a missing folder: exit $code, not 2"
run --tree "$tree" --changed
[ "$code" = 2 ] || fail "--changed: exit $code, not 2"
run --tree "$tree" --again
[ "$code" = 2 ] || fail "--again: exit $code, not 2"

# This clone's rules over a tree holding no bin/ and no envs/build-kind.sh:
# the environment versions rule reads the tree's tables through the
# clone's bin/digest-map, whose own clone's map has versions the tree has
# no lock for.
case="the clone's tools"
tools="$scratch/tools"
mkdir -p "$tools/lib" "$tools/envs/tools/1"
katana_copy "$tools/lib/katana.sh" || exit 1
digest_map "$tools/lib/katana.sh" --tools tools/1 tools/1=unpublished || exit 1
lab_table "$tools/lib/katana.sh" || exit 1
echo 'pkg==1' > "$tools/envs/tools/1/requirements.lock"
git init -q "$tools"
git -C "$tools" add -A
expect pass "$tools" "environment versions match the digest map"
rm "$tools/envs/tools/1/requirements.lock"
git -C "$tools" add -A
expect fail "$tools" "environment versions match the digest map"

# A clone of this one, its working tree's edits and untracked files copied
# in and committed, so it passes every rule over the tree. Its tests/bin
# tests are swapped for one that always fails, a fake uvx fails shellcheck,
# actionlint and ruff, and a stub bin/envrun fails the Python tests, so a
# full --tree run of it over itself passes only if it skips them all.
case="a full run"
home="$scratch/home"
mkdir -p "$scratch/path"
git -c advice.detachedHead=false clone -q --shared . "$home"
{ git diff -z --name-only --diff-filter=d HEAD; git ls-files -z --others --exclude-standard; } |
    tar --null -T - -cf - | tar -xf - -C "$home"
git diff -z --name-only --diff-filter=D HEAD | (cd "$home" && xargs -0 -r rm -f --)
rm "$home"/tests/bin/test_*.sh
printf '#!/bin/bash\n# bin/check name: boom test\necho boom\n' > "$home/tests/bin/test_boom.sh"
printf '#!/bin/bash\necho envrun ran\nexit 1\n' > "$home/bin/envrun"
printf '#!/bin/bash\necho "uvx ran"\n' > "$scratch/path/uvx"
chmod +x "$scratch/path/uvx" "$home/bin/envrun" "$home/tests/bin/test_boom.sh"
git -C "$home" add -A
git -C "$home" -c user.name=t -c user.email=t@t commit -q -m fixture
git -C "$home" update-ref refs/remotes/origin/main HEAD
# Unset GITHUB_EVENT_NAME, so in a pull request's CI run bin/run-proof
# --check doesn't take the fixture for that pull request.
out="$(cd "$scratch" && env -u GITHUB_EVENT_NAME PATH="$scratch/path:$PATH" "$home/bin/check" --tree "$home" 2>&1)"
code=$?
[ "$code" = 0 ] || fail "exit $code: $out"
lacks "All checks passed."
[ "$(tail -n1 <<< "$out")" = "The rules over $home passed; a --tree run records no pass." ] || fail "last line: $(tail -n1 <<< "$out")"
[ ! -e "$home/.git/iris/check-passed" ] || fail "recorded a pass: $(cat "$home/.git/iris/check-passed")"
