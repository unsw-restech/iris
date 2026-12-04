#!/bin/bash
# bin/check-changed, which picks bin/check --changed's checks, in a
# throwaway repo with its own origin/main: a test covers a concern file by
# holding a rule's name, any other file by naming its path in code, not in
# a comment, so a change to the runner or to one half of the test helpers
# reaches only its own tests, and a slow check is listed for the paths its
# registration names. Then bin/check --changed itself in a scratch site
# tree: the tests it runs and the names it gives them, its shellcheck of
# changed scripts only, every rule over the tree, no pass recorded for
# .githooks/pre-push, a change to bin/check running the test naming it,
# and a change every test covers sent to a full run; and a full bin/check
# on a tree a full run already passed, which runs the rules alone and
# records its pass unless --again.
# Prints each failed case and nothing on success, so bin/check can run it.
#
#   tests/bin/test_check_changed.sh
#
# bin/check name: check-changed test

cd "$(dirname "$(readlink -f "$0")")/../.." || exit 1
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
. tests/bin/lib.sh

repo="$scratch/repo"
mkdir -p "$repo/bin/check.d" "$repo/tests/bin" "$repo/lib" "$repo/.github/workflows" "$repo/_archive/old" "$repo/envs/tools/1"
# This clone's bin/check, whose slow checks' registrations bin/check-changed
# reads, beside two concern files of its own.
cp bin/check bin/check-changed bin/check-passed bin/tracked-tree "$repo/bin/"
printf '%s\n' 'check "alpha rule" alpha' 'check "alpha other" alpha_other' > "$repo/bin/check.d/alpha.sh"
printf '%s\n' 'check "beta rule" beta' > "$repo/bin/check.d/beta.sh"
echo 'site_tree() { :; }' > "$repo/tests/bin/lib.sh"
echo 'lab_table() { :; }' > "$repo/tests/bin/tables.sh"
printf '#!/bin/bash\necho run\n' > "$repo/bin/run"
printf '#!/bin/bash\necho run-more\n' > "$repo/bin/run-more"
echo 'name: ci' > "$repo/.github/workflows/ci.yml"
echo 'x = 1' > "$repo/lib/tool.py"
echo 'notes' > "$repo/notes.md"
echo 'old' > "$repo/_archive/old/form.sh"
echo 'a dot' > "$repo/lib/a.b"
echo 'gone soon' > "$repo/bin/gone"
echo 'pkg==1' > "$repo/envs/tools/1/requirements.lock"
# test_run.sh names bin/run; test_more.sh names bin/run-more, which holds
# bin/run inside it; test_other.sh names bin/run only on its name line.
printf '#!/bin/bash\n# bin/check name: run test\n# so bin/check can run it\nbin/run\n' > "$repo/tests/bin/test_run.sh"
printf '#!/bin/bash\n"$repo"/bin/run-more\n' > "$repo/tests/bin/test_more.sh"
printf '#!/bin/bash\n# bin/check name: bin/run\ntrue\n' > "$repo/tests/bin/test_other.sh"
# test_dot.sh names lib/aXb, which lib/a.b matches only as a regex; test_gone.sh
# names bin/gone, to be deleted.
printf '#!/bin/bash\nlib/aXb\n' > "$repo/tests/bin/test_dot.sh"
printf '#!/bin/bash\nbin/gone\n' > "$repo/tests/bin/test_gone.sh"
# test_alpha.sh holds the name of a rule alpha.sh registers and uses the
# site helpers; test_beta.sh holds beta.sh's rule's name and uses the table
# helpers, naming alpha.sh's rule and tests/bin/lib.sh only in a comment;
# test_runner.sh names bin/check in code, test_run.sh only in a comment.
printf '#!/bin/bash\n. tests/bin/lib.sh\nexpect pass tree "alpha rule"\n' > "$repo/tests/bin/test_alpha.sh"
printf '#!/bin/bash\n  # not "alpha rule", nor tests/bin/lib.sh\n. tests/bin/tables.sh\nexpect pass tree "beta rule"\n' > "$repo/tests/bin/test_beta.sh"
printf '#!/bin/bash\n"$repo"/bin/check --tree tree\n' > "$repo/tests/bin/test_runner.sh"
git -C "$repo" init -q -b main
git -C "$repo" add -A
git -C "$repo" -c user.name=t -c user.email=t@t commit -q -m fixture
git -C "$repo" update-ref refs/remotes/origin/main HEAD

fail() { echo "check-changed $1"; }
# listed: runs bin/check-changed in the repo, its output to $out.
listed() { out="$("$repo/bin/check-changed")"; code=$?; }
has() { grep -qxF "$(printf '%s\t%s' "$1" "$2")" <<< "$out" || fail "$case: no line '$1 $2'"; }
lacks() { ! grep -qxF "$(printf '%s\t%s' "$1" "$2")" <<< "$out" || fail "$case: a line '$1 $2'"; }

case="nothing changed"
listed
[ "$code" = 1 ] || fail "$case: exit $code, not 1"

case="an edited script"
echo '# more' >> "$repo/bin/run"
listed
[ "$code" = 0 ] || fail "$case: exit $code"
has file bin/run
has test tests/bin/test_run.sh
has check shellcheck
lacks test tests/bin/test_more.sh
lacks test tests/bin/test_other.sh
lacks untested bin/run
lacks check actionlint
git -C "$repo" checkout -q -- bin/run

case="an untracked file and a workflow"
echo 'new' > "$repo/new.md"
echo '# more' >> "$repo/.github/workflows/ci.yml"
listed
[ "$code" = 0 ] || fail "$case: exit $code"
has file new.md
has untested new.md
has check actionlint
lacks check ruff
rm "$repo/new.md"; git -C "$repo" checkout -q -- .github/workflows/ci.yml

case="a Python file and a changed test"
echo 'y = 2' >> "$repo/lib/tool.py"
echo '# more' >> "$repo/tests/bin/test_other.sh"
listed
has check ruff
has check "synthetic-dataset test"
has test tests/bin/test_other.sh
lacks untested tests/bin/test_other.sh
git -C "$repo" checkout -q -- lib/tool.py tests/bin/test_other.sh

case="a dotted path, a deleted file and an environment"
echo '# more' >> "$repo/lib/a.b"
rm "$repo/bin/gone"
echo 'pkg==2' > "$repo/envs/tools/1/requirements.lock"
listed
has untested lib/a.b
lacks test tests/bin/test_dot.sh
has file bin/gone
has test tests/bin/test_gone.sh
# A rule over the tree, which --changed always runs, is never listed.
lacks check "environment versions match the digest map"
has check "synthetic-dataset test"
git -C "$repo" checkout -q -- lib/a.b bin/gone envs

case="a committed change on a branch"
echo '# more' >> "$repo/bin/run-more"
git -C "$repo" -c user.name=t -c user.email=t@t commit -q -am more
listed
has test tests/bin/test_more.sh
lacks test tests/bin/test_run.sh
# Given HEAD as the base, the commit is no change.
"$repo/bin/check-changed" HEAD > /dev/null
code=$?
[ "$code" = 1 ] || fail "a base given: exit $code, not 1"
git -C "$repo" reset -q --hard origin/main

# A recorded full pass nearest HEAD is the base (bin/check-passed --last):
# only what changed since it is listed.
passed="$repo/.git/iris/check-passed"
# record_pass: records the working tree as a full pass on HEAD, as a
# passing bin/check does.
record_pass() { (cd "$repo" && bin/check-passed --record "$(bin/tracked-tree)"); }

case="no pass recorded"
echo '# more' >> "$repo/bin/run"
listed
has base "the merge-base with origin/main"
git -C "$repo" checkout -q -- bin/run

case="a pass on the branch"
echo '# more' >> "$repo/bin/run-more"
git -C "$repo" -c user.name=t -c user.email=t@t commit -q -am more
record_pass
echo '# more' >> "$repo/bin/run"
listed
has base "the full pass on $(git -C "$repo" rev-parse --short HEAD)"
has test tests/bin/test_run.sh
lacks test tests/bin/test_more.sh
lacks file bin/run-more
git -C "$repo" checkout -q -- bin/run

case="nothing changed since the pass"
listed
[ "$code" = 1 ] || fail "$case: exit $code, not 1"
has base "the full pass on $(git -C "$repo" rev-parse --short HEAD)"

case="a pass that saw an edit since undone"
echo '# edit' >> "$repo/bin/run"
record_pass
git -C "$repo" checkout -q -- bin/run
listed
has file bin/run
lacks file bin/run-more

case="a given base over a pass"
"$repo/bin/check-changed" origin/main > "$scratch/given"
grep -qxF "$(printf 'base\torigin/main')" "$scratch/given" || fail "$case: no line 'base origin/main'"
grep -qxF "$(printf 'file\tbin/run-more')" "$scratch/given" || fail "$case: bin/run-more not listed"

case="a pass off the branch"
git -C "$repo" switch -q -c other origin/main
echo '# other' >> "$repo/notes.md"
git -C "$repo" -c user.name=t -c user.email=t@t commit -q -am other
record_pass
git -C "$repo" switch -q main
git -C "$repo" branch -q -D other
echo '# more' >> "$repo/bin/run"
listed
# The newest record is other's, not on main, so main's earlier pass is used.
has base "the full pass on $(git -C "$repo" rev-parse --short HEAD)"
lacks file notes.md
git -C "$repo" checkout -q -- bin/run

# A pass recorded later on an older commit, as a main clone records one on
# the main a branch then merges: the pass nearest HEAD is still the base.
case="a newer pass further back"
git -C "$repo" switch -q --detach origin/main
record_pass
git -C "$repo" switch -q main
echo '# more' >> "$repo/bin/run"
listed
has base "the full pass on $(git -C "$repo" rev-parse --short HEAD)"
lacks file bin/run-more
git -C "$repo" checkout -q -- bin/run

# A record written by hand, since git keeps every tree a test can make.
case="a pass whose tree git no longer holds"
: > "$passed"
echo "0123456789abcdef0123456789abcdef01234567 2026-01-01T00:00:00Z $(git -C "$repo" rev-parse --short HEAD)" >> "$passed"
echo '# more' >> "$repo/bin/run"
listed
has base "the merge-base with origin/main"
has file bin/run-more
git -C "$repo" checkout -q -- bin/run
rm -f "$passed"
git -C "$repo" reset -q --hard origin/main

case="an archived script"
echo '# more' >> "$repo/_archive/old/form.sh"
listed
has file _archive/old/form.sh
lacks check shellcheck
git -C "$repo" checkout -q -- _archive

# A concern file reaches the tests holding the full name of a rule it
# registers, in code, and no others.
case="a concern file"
echo '# more' >> "$repo/bin/check.d/alpha.sh"
listed
has test tests/bin/test_alpha.sh
lacks test tests/bin/test_beta.sh
lacks test tests/bin/test_runner.sh
lacks untested bin/check.d/alpha.sh
git -C "$repo" checkout -q -- bin/check.d

# A test still holding a renamed rule's old name is listed, and fails there.
case="a renamed rule"
sed -i 's/alpha rule/alpha renamed/' "$repo/bin/check.d/alpha.sh"
listed
has test tests/bin/test_alpha.sh
lacks test tests/bin/test_beta.sh
git -C "$repo" checkout -q -- bin/check.d

case="a concern file whose rules no test holds"
echo 'check "gamma rule" gamma' > "$repo/bin/check.d/gamma.sh"
listed
has untested bin/check.d/gamma.sh
lacks test tests/bin/test_alpha.sh
rm "$repo/bin/check.d/gamma.sh"

# The runner reaches the tests naming it in code, not in a comment.
case="the runner"
echo '# more' >> "$repo/bin/check"
listed
has test tests/bin/test_runner.sh
lacks test tests/bin/test_run.sh
lacks test tests/bin/test_alpha.sh
git -C "$repo" checkout -q -- bin/check

# Each half of the test helpers reaches its own users; a comment naming one
# covers nothing.
case="the site helpers"
echo '# more' >> "$repo/tests/bin/lib.sh"
listed
has test tests/bin/test_alpha.sh
lacks test tests/bin/test_beta.sh
git -C "$repo" checkout -q -- tests/bin/lib.sh

case="the table helpers"
echo '# more' >> "$repo/tests/bin/tables.sh"
listed
has test tests/bin/test_beta.sh
lacks test tests/bin/test_alpha.sh
git -C "$repo" checkout -q -- tests/bin/tables.sh

# A slow check is listed for the paths its registration line names, and
# not for one it excludes.
case="a slow check's registration"
printf '%s\n' "check \"notes lint\" --reads 'notes.* !notes.txt' true" >> "$repo/bin/check"
git -C "$repo" -c user.name=t -c user.email=t@t commit -q -am "notes lint"
git -C "$repo" update-ref refs/remotes/origin/main HEAD
echo 'txt' > "$repo/notes.txt"
listed
lacks check "notes lint"
echo '# more' >> "$repo/notes.md"
listed
has check "notes lint"
rm "$repo/notes.txt"
git -C "$repo" checkout -q -- notes.md

case="a base that doesn't resolve"
"$repo/bin/check-changed" no-such-commit 2> /dev/null
code=$?
[ "$code" = 2 ] || fail "$case: exit $code, not 2"

# bin/check --changed in a clone of this one, its working tree's edits and
# untracked files copied in, so it passes every rule over the tree as
# --changed runs them all (the library copies' rule reads its history).
# Its tests/bin tests are swapped for three: test_notes.sh names notes.md
# and bin/check and fails unless it reads "pass"; test_boom.sh always
# fails; test_idle.sh passes and is there so a change to two tests leaves
# one uncovered. Each names common.txt in code and bin/check in a comment,
# which covers nothing. A fake uvx stands in for shellcheck, flagging each
# script it is given, so the run shows which files it checked.
site="$scratch/site"
mkdir -p "$scratch/path"
# A pull_request run in CI sits on a detached merge commit, and CI's git
# 2.56.1 prints the detached-HEAD advice when it clones one, despite -q,
# which bin/check reads as this test's failure; the desktop's 2.34.1
# prints none (#250).
git -c advice.detachedHead=false clone -q --shared . "$site"
{ git diff -z --name-only --diff-filter=d HEAD; git ls-files -z --others --exclude-standard; } |
    tar --null -T - -cf - | tar -xf - -C "$site"
git diff -z --name-only --diff-filter=D HEAD | (cd "$site" && xargs -0 -r rm -f --)
rm "$site"/tests/bin/test_*.sh
printf '#!/bin/bash\n# bin/check name: notes test\n# so bin/check can run it\n: common.txt bin/check\ngrep -q pass notes.md || echo "notes.md: no pass"\n' > "$site/tests/bin/test_notes.sh"
printf '#!/bin/bash\n# bin/check name: boom test\n# so bin/check can run it\n: common.txt\necho boom\n' > "$site/tests/bin/test_boom.sh"
printf '#!/bin/bash\n# bin/check name: idle test\n# so bin/check can run it\n: common.txt\ntrue\n' > "$site/tests/bin/test_idle.sh"
printf '#!/bin/bash\necho old\n' > "$site/bin/old-tool"
echo 'start' > "$site/notes.md"
echo 'common' > "$site/common.txt"
printf '#!/bin/bash\ncat > /dev/null\necho "-:1:1: checked"\n' > "$scratch/path/uvx"
chmod +x "$scratch/path/uvx" "$site/bin/old-tool" "$site"/tests/bin/test_*.sh
git -C "$site" add -A
git -C "$site" -c user.name=t -c user.email=t@t commit -q -m fixture
git -C "$site" update-ref refs/remotes/origin/main HEAD
# Unset GITHUB_EVENT_NAME, so in a pull request's CI run bin/run-proof
# --check doesn't take the fixture for that pull request.
# full [<arg>]: runs bin/check in the site, its output to $out.
full() { out="$(cd "$site" && env -u GITHUB_EVENT_NAME PATH="$scratch/path:$PATH" bin/check "$@" 2>&1)"; code=$?; }
changed() { full --changed; }
ran_fail() { grep -qxF "FAIL: $1" <<< "$out" || fail "--changed $case: no FAIL: $1"; }
no_fail() { ! grep -qxF "FAIL: $1" <<< "$out" || fail "--changed $case: FAIL: $1"; }

case="nothing changed"
changed
[ "$code" = 2 ] || fail "--changed $case: exit $code, not 2"

case="a failing test and a new script"
printf '#!/bin/bash\necho new\n' > "$site/bin/new-tool"
echo 'fail' > "$site/notes.md"
changed
[ "$code" = 1 ] || fail "--changed $case: exit $code, not 1"
ran_fail "notes test"
no_fail "boom test"
# A failing run names the tests it ran on the line before FAILED:.
[ "$(tail -n2 <<< "$out" | sed -n 1p)" = "tests/bin tests run: notes test" ] ||
    fail "--changed $case: the line before FAILED: isn't the tests run: $(tail -n2 <<< "$out" | sed -n 1p)"
ran_fail shellcheck
grep -qF "bin/new-tool:1:1: checked" <<< "$out" || fail "--changed $case: shellcheck skipped the untracked script"
! grep -qF "bin/old-tool" <<< "$out" || fail "--changed $case: shellcheck read an unchanged script"
rm "$site/bin/new-tool"

case="a committed pass"
echo 'pass' > "$site/notes.md"
git -C "$site" -c user.name=t -c user.email=t@t commit -q -am pass
changed
[ "$code" = 0 ] || fail "--changed $case: exit $code: $out"
(cd "$site" && bin/check-passed HEAD) && fail "--changed $case: recorded a pass for pre-push"
# The last line names the tests/bin tests it ran, so a run need not be
# repeated by hand to learn which did.
last="$(tail -n1 <<< "$out")"
[[ "$last" == *"; tests/bin tests run: notes test); commit on a full run." ]] ||
    fail "--changed $case: last line names no tests run: $last"

case="two tests"
echo '# more' >> "$site/tests/bin/test_boom.sh"
echo 'fail' > "$site/notes.md"
changed
ran_fail "boom test"
ran_fail "notes test"
grep -qxF "tests/bin tests run: boom test, notes test" <<< "$out" || fail "--changed $case: both tests not named in order"
git -C "$site" checkout -q -- tests/bin/test_boom.sh notes.md

# A change every tests/bin test covers would take as long as a full run and
# record no pass, so --changed runs no check and sends the run to a full
# one (the retro of #241's session, whose --changed after a bin/check edit
# ran all 61 tests in 5 minutes, then the full run again).
case="every test covered"
echo '# more' >> "$site/common.txt"
changed
[ "$code" = 2 ] || fail "--changed $case: exit $code, not 2"
grep -qF "run bin/check, or bin/check <text>" <<< "$out" || fail "--changed $case: no line sending the run to bin/check: $out"
! grep -q "^FAIL: \|^tests/bin tests run" <<< "$out" || fail "--changed $case: ran a check: $out"
git -C "$site" checkout -q -- common.txt

# A change to bin/check runs the tests naming it in code, not every test.
case="the runner"
echo '# more' >> "$site/bin/check"
changed
[ "$code" != 2 ] || fail "--changed $case: exit 2: $out"
grep -qxF "tests/bin tests run: notes test" <<< "$out" || fail "--changed $case: not the notes test alone: $(tail -n3 <<< "$out")"
git -C "$site" checkout -q -- bin/check

# A rule over the tree runs whatever changed, no test naming the page.
# origin/main moves up to the committed notes.md, so the page is the only
# change and no tests/bin test runs.
case="a page no test names"
git -C "$site" update-ref refs/remotes/origin/main HEAD
echo '<a href="/root">root</a>' >> "$site/guide/index.html"
changed
[ "$code" = 1 ] || fail "--changed $case: exit $code, not 1"
ran_fail "root-absolute links"
grep -qxF "tests/bin tests run: none" <<< "$out" || fail "--changed $case: no 'tests/bin tests run: none' line: $(tail -n3 <<< "$out")"
git -C "$site" checkout -q -- guide/index.html

# A full run on a tree a full run passed runs the rules over the tree and
# no slow check: test_boom.sh, which always fails, stays quiet, while the
# untracked file's rule, which reads what the tree doesn't hold, still runs.
case="a full run on a passed tree"
(cd "$site" && bin/check-passed --record "$(bin/tracked-tree)")
full
[ "$code" = 0 ] || fail "$case: exit $code: $out"
grep -qF "A full run already passed on tree" <<< "$out" || fail "$case: no line saying the tree passed before: $out"
! grep -q "^FAIL: " <<< "$out" || fail "$case: ran a slow check: $out"
[ "$(tail -n1 <<< "$out")" = "All checks passed." ] || fail "$case: last line: $(tail -n1 <<< "$out")"
[ "$(grep -c "^$(cd "$site" && bin/tracked-tree) " "$site/.git/iris/check-passed")" = 2 ] ||
    fail "$case: the pass isn't recorded again"
echo 'stray' > "$site/stray.txt"
full
[ "$code" = 1 ] || fail "$case, an untracked file: exit $code, not 1"
grep -qxF "FAIL: untracked file the checks can't see (git add -N it)" <<< "$out" || fail "$case, an untracked file: its rule didn't run: $out"
! grep -qxF "FAIL: boom test" <<< "$out" || fail "$case, an untracked file: ran a slow check"
rm "$site/stray.txt"
# --again on that tree runs the slow checks: test_boom.sh fails. A stub
# bin/envrun keeps the Python tests' containers out, and the tree with it
# is recorded as passed, so only --again can run them.
case="--again on a passed tree"
printf '#!/bin/bash\n' > "$site/bin/envrun"
(cd "$site" && bin/check-passed --record "$(bin/tracked-tree)")
full --again
! grep -qF "A full run already passed" <<< "$out" || fail "$case: took the repeat path"
grep -qxF "FAIL: boom test" <<< "$out" || fail "$case: the slow checks didn't run: $(tail -n3 <<< "$out")"
git -C "$site" checkout -q -- bin/envrun
