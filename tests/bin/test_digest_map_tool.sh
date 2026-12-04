#!/bin/bash
# bin/digest-map, the one reader and writer of lib/katana.sh's two tables
# as text (#266, #276). First pin on standard input, on fixture texts,
# each case checking stdout byte for byte and the exit status: an org
# digest, unpublished and an author's container; the org's own registry
# written in full, which is no author's; CRLF input and a last line with
# no newline; a blank and a comment line passing; a lab table line shaped
# like an author's map line, left as it is; no map or no lab table (exit
# 3); a refused line in either table (exit 1), naming standard input; and
# bad usage (exit 2), the removed list and list --authors among it
# (#286). It covers lib/katana.sh's iris_is_author_env, which the tool
# sources.
#
# Then entries and pin <commit> (#277), against a small git repo holding
# a copy of the tool and lib/katana.sh: the five-field listing of both
# tables in lib/katana.sh and each library copy, at a commit and in the
# working tree, where an uncommitted edit and an untracked copy count and
# an ignored copy doesn't; --authors; "-" for standard input; pin of
# lib/katana.sh and of a copy at a commit; a CRLF copy read as its LF self
# and pinned with its endings kept; a commit with no lib/katana.sh and a
# copy with no lab table (exit 3); bad usage and an unknown commit (exit
# 2); and each refusal (exit 1) naming its file and line and showing an
# entry's form, in either table: a padded line, a trailing comment, a
# quoted or expanded value, a ")" after an entry, a table set before or
# after it, a second declare, a duplicate key and an unclosed table, while
# a blank and a comment line in a table pass.
#
# Then author, digest and ref (#278), each with an author's container and
# the org's, an unpublished version and one not in the map, and history
# over commits adding and publishing versions, a commit whose
# lib/katana.sh holds no map adding nothing, a padded line refused.
#
# Then set and remove (#279), on a file in place and on standard input: an
# existing key and a new one in either table, an absent key removed as a
# no-op, each on LF, CRLF and a last line with no newline, every other
# byte kept; a refused file refused alike and left untouched; the table
# written missing (exit 3), the other not needed; bad usage (exit 2); and
# a write in place keeping the file's mode and leaving nothing beside it.
#
# Then the questions' --value, registry, and entries' --file and --table,
# --file reading its file alone.
# Prints each failed case and nothing on success, so bin/check can run it.
#
#   tests/bin/test_digest_map_tool.sh
#
# bin/check name: digest map tool test

cd "$(dirname "$(readlink -f "$0")")/../.." || exit 1
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT

fail() { echo "digest map tool: $*"; }
a=sha256:$(printf 'a%.0s' {1..64})
b=sha256:$(printf 'b%.0s' {1..64})
c=sha256:$(printf 'c%.0s' {1..64})
author="ghcr.io/some-author/iris-env@$b"
org="ghcr.io/unsw-restech/iris-env@$c"
open='declare -gA IRIS_ENV_DIGESTS=('
labs='declare -gA IRIS_LAB_ENVS=('

# text <file> <line>...: <file> holding each <line> and a newline after it.
text() { local f="$1"; shift; printf '%s\n' "$@" > "$f"; }
# crlf <from> <to>: <to> is <from> with every newline written \r\n.
crlf() { sed 's/$/\r/' "$1" > "$2"; }
# chop <from> <to>: <to> is <from> without its last newline.
chop() { head -c -1 "$1" > "$2"; }

# The map with an org digest, unpublished and an author's container, a
# comment line in it, no entry to bash or the tool, and around it a
# comment and the lab table, whose line is shaped like a map line.
text "$scratch/mixed" '# the digest map' "$open" \
    "    [ct/1]=$a" '    [ct/2]=unpublished' "    [ct/3]=$author" '    # not an entry' ')' \
    "$labs" "    [ct-lab]=$author" ')'
text "$scratch/mixed.pinned" '# the digest map' "$open" \
    "    [ct/1]=$a" '    [ct/2]=unpublished' "    [ct/3]=$b" '    # not an entry' ')' \
    "$labs" "    [ct-lab]=$author" ')'

# The org's own registry written in full is no author's container.
text "$scratch/org" "$open" "    [ct/1]=$org" ')' "$labs" ')'
: > "$scratch/empty"

# CRLF input; and a last line with no newline, CRLF or not.
crlf "$scratch/mixed" "$scratch/crlf"
crlf "$scratch/mixed.pinned" "$scratch/crlf.pinned"
chop "$scratch/mixed" "$scratch/open-end"
chop "$scratch/mixed.pinned" "$scratch/open-end.pinned"
chop "$scratch/crlf" "$scratch/crlf-open-end"
chop "$scratch/crlf.pinned" "$scratch/crlf-open-end.pinned"

# No map; and a map with no lab table.
text "$scratch/no-map" '# no map here' "    [ct/1]=$a"
text "$scratch/no-labs" "$open" "    [ct/1]=$a" ')'

# A line bash reads that the tool can't, refused by the one grammar
# entries reads by, in either table (#274, #286): a padded map line, a
# padded lab table line and a map entry set after the map. Which lines it
# refuses is the entries cases' below. A blank line and a comment in a
# table are no entries.
text "$scratch/padded" "$open" "    [ct/1]=$a" "  [ct/2]=$author" ')' "$labs" ')'
text "$scratch/lab-padded" "$open" "    [ct/1]=$a" ')' "$labs" '  [ct-lab]=ct/1' ')'
text "$scratch/set-after" "$open" "    [ct/1]=$a" ')' "IRIS_ENV_DIGESTS[ct/2]=$author" "$labs" ')'
text "$scratch/blank" "$open" "    [ct/1]=$a" '' '  # a comment' ')' "$labs" ')'

# runs <input> <expected stdout> <expected status> <args>...: bin/digest-map
# <args> on <input> prints exactly <expected stdout>'s bytes and exits
# with <expected status>; a refusal or a missing table (status 1 or 3)
# names its input on stderr.
runs() {
    local in="$1" want="$2" status="$3" got="$scratch/got" err="$scratch/err" rc
    shift 3
    bin/digest-map "$@" < "$scratch/$in" > "$got" 2> "$err"
    rc=$?
    [ "$rc" = "$status" ] || fail "$* on $in exited $rc, not $status: $(cat "$err")"
    cmp -s "$got" "$scratch/$want" ||
        { fail "$* on $in printed:"; od -c "$got" | sed 's/^/  /'; }
    case "$status" in
        1 | 3) command grep -q 'standard input' "$err" ||
            fail "$* on $in's refusal doesn't name its input: $(cat "$err")" ;;
    esac
}

#    input            expected stdout           status  args
runs mixed            mixed.pinned              0       pin
runs org              org                       0       pin
runs crlf             crlf.pinned               0       pin
runs open-end         open-end.pinned           0       pin
runs crlf-open-end    crlf-open-end.pinned      0       pin
runs blank            blank                     0       pin
runs no-map           empty                     3       pin
runs no-labs          empty                     3       pin
runs padded           empty                     1       pin
runs lab-padded       empty                     1       pin
runs set-after        empty                     1       pin
runs mixed            empty                     2       list
runs mixed            empty                     2       list --authors
runs mixed            empty                     2       is-author
runs mixed            empty                     2       validate
runs mixed            empty                     2

# entries and pin <commit>, against a small git repo: its lib/katana.sh is
# this clone's, copied through katana_copy with a map and a lab table of
# its own, beside a copy of the tool, which sources it.
. tests/bin/tables.sh
repo="$scratch/repo"
git init -q "$repo"
git -C "$repo" config core.autocrlf false
gitc() { git -C "$repo" -c user.name=t -c user.email=t@example.org "$@"; }
echo "# no map yet" > "$repo/README.md"
gitc add -A
gitc commit -q -m "no map"
before_map="$(git -C "$repo" rev-parse HEAD)"
mkdir -p "$repo/bin" "$repo/lib" "$repo/workflows/seg/lib" "$repo/workflows/new/lib" "$repo/workflows/junk/lib"
cp bin/digest-map "$repo/bin/"
katana_copy "$repo/lib/" || fail "katana_copy failed"
digest_map "$repo/lib/katana.sh" "ct/1=$a" ct/2=unpublished "ct/3=$author" || fail "digest_map failed"
lab_table "$repo/lib/katana.sh" ct-lab=ct/2 || fail "lab_table failed"
# A library copy holding both tables, a blank and a comment line in each.
text "$repo/workflows/seg/lib/katana.sh" '# seg' "$open" "    [ct/1]=$a" '' "    [ct/3]=$author" ')' \
    "$labs" '    # a comment' '    [ct-lab]=ct/1' ')'
echo 'workflows/junk/' > "$repo/.gitignore"
gitc add -A
gitc commit -q -m "maps"
# In the working tree only: an edit to seg's copy, an untracked copy, and
# an ignored one, which bash would read otherwise and never counts.
text "$repo/workflows/seg/lib/katana.sh" '# seg' "$open" "    [ct/1]=$a" '' "    [ct/3]=$author" ')' \
    "$labs" '    # a comment' '    [ct-lab]=ct/3' ')'
text "$repo/workflows/new/lib/katana.sh" "$open" "    [ct/1]=$a" ')' "$labs" ')'
text "$repo/workflows/junk/lib/katana.sh" "$open" "  [ct/1]=$a" ')'

# at <line>: lib/katana.sh's line number of <line>, found by grep.
at() { command grep -nxF -- "$1" "$repo/lib/katana.sh" | cut -d: -f1; }
lib=lib/katana.sh seg=workflows/seg/lib/katana.sh new=workflows/new/lib/katana.sh
l1="$(at "    [ct/1]=$a")" l2="$(at '    [ct/2]=unpublished')" l3="$(at "    [ct/3]=$author")"
ll="$(at '    [ct-lab]=ct/2')"
printf '%s\t%s\t%s\t%s\t%s\n' \
    $lib "$l1" digests ct/1 "$a" $lib "$l2" digests ct/2 unpublished $lib "$l3" digests ct/3 "$author" \
    $lib "$ll" labs ct-lab ct/2 \
    $seg 3 digests ct/1 "$a" $seg 5 digests ct/3 "$author" $seg 9 labs ct-lab ct/1 > "$scratch/head.entries"
printf '%s\t%s\t%s\t%s\t%s\n' \
    $lib "$l1" digests ct/1 "$a" $lib "$l2" digests ct/2 unpublished $lib "$l3" digests ct/3 "$author" \
    $lib "$ll" labs ct-lab ct/2 \
    $new 2 digests ct/1 "$a" \
    $seg 3 digests ct/1 "$a" $seg 5 digests ct/3 "$author" $seg 9 labs ct-lab ct/3 > "$scratch/tree.entries"
printf '%s\t%s\t%s\t%s\t%s\n' $lib "$l3" digests ct/3 "$author" $seg 5 digests ct/3 "$author" > "$scratch/authors.entries"
printf '%s\t%s\t%s\t%s\t%s\n' - 3 digests ct/1 "$a" - 5 digests ct/3 "$author" - 9 labs ct-lab ct/3 > "$scratch/stdin.entries"
sed "s|^    \[ct/3\]=$author\$|    [ct/3]=$b|" "$repo/lib/katana.sh" > "$scratch/lib.pinned"
text "$scratch/seg.pinned" '# seg' "$open" "    [ct/1]=$a" '' "    [ct/3]=$b" ')' \
    "$labs" '    # a comment' '    [ct-lab]=ct/1' ')'

# rruns <stdin> <expected stdout> <expected status> <args>...: as runs, with
# the repo's tool, <stdin> a file's path, and a status of 1 or 3 naming
# nothing in particular; the caller checks stderr in $scratch/err.
rruns() {
    local in="$1" want="$2" status="$3" got="$scratch/got" rc
    shift 3
    "$repo/bin/digest-map" "$@" < "$in" > "$got" 2> "$scratch/err"
    rc=$?
    [ "$rc" = "$status" ] || fail "$* on $in exited $rc, not $status: $(cat "$scratch/err")"
    cmp -s "$got" "$want" ||
        { fail "$* on $in printed:"; od -c "$got" | sed -n 1,20p | sed 's/^/  /'; }
}

#      stdin                         expected stdout             status  args
rruns  /dev/null                     "$scratch/head.entries"     0       entries HEAD
rruns  /dev/null                     "$scratch/tree.entries"     0       entries
rruns  /dev/null                     "$scratch/authors.entries"  0       entries --authors HEAD
rruns  "$repo/$seg"                  "$scratch/stdin.entries"    0       entries -
rruns  /dev/null                     "$scratch/lib.pinned"       0       pin HEAD
rruns  /dev/null                     "$scratch/seg.pinned"       0       pin HEAD "$seg"
rruns  /dev/null                     "$scratch/empty"            3       entries "$before_map"
command grep -q "lib/katana.sh" "$scratch/err" ||
    fail "entries at a commit with no lib/katana.sh doesn't name it: $(cat "$scratch/err")"
rruns  /dev/null                     "$scratch/empty"            3       pin "$before_map"
rruns  /dev/null                     "$scratch/empty"            2       entries no-such-commit
rruns  /dev/null                     "$scratch/empty"            2       entries --all
rruns  /dev/null                     "$scratch/empty"            2       pin HEAD a b

# A CRLF copy reads as its LF self, at a commit and in the working tree,
# and pin keeps its line endings.
crlf "$repo/$seg" "$scratch/seg.crlf"
cp "$scratch/seg.crlf" "$repo/$seg"
rm "$repo/$new"
gitc add -A
gitc commit -q -m "crlf"
command grep -v "	ct-lab	ct/1$" "$scratch/tree.entries" | command grep -v "^$new	" > "$scratch/crlf.entries"
rruns  /dev/null                     "$scratch/crlf.entries"     0       entries HEAD
rruns  /dev/null                     "$scratch/crlf.entries"     0       entries
sed 's/$/\r/' "$scratch/seg.pinned" | sed "s|\[ct-lab\]=ct/1|[ct-lab]=ct/3|" > "$scratch/seg.crlf.pinned"
rruns  /dev/null                     "$scratch/seg.crlf.pinned"  0       pin HEAD "$seg"

# A copy with no lab table, or none at all, is a missing table, status 3,
# naming the file.
text "$repo/$new" "$open" "    [ct/1]=$a" ')'
rruns  /dev/null                     "$scratch/empty"            3       entries
command grep -qF "$new" "$scratch/err" || fail "a copy with no lab table isn't named: $(cat "$scratch/err")"
rm "$repo/$new"

# refuses <line number> <line>...: a working-tree copy holding <line>s is
# refused, exit 1 and nothing on stdout, naming the copy and <line number>
# and showing the form an entry takes; the repo's tree passes without it.
refuses() {
    local n="$1"
    shift
    text "$repo/$new" "$@"
    rruns /dev/null "$scratch/empty" 1 entries
    command grep -qF "$new line $n" "$scratch/err" ||
        fail "refusal of line $n doesn't name '$new line $n': $(cat "$scratch/err") (copy: $*)"
    command grep -qF '    [<' "$scratch/err" ||
        fail "refusal of line $n doesn't show an entry's form: $(cat "$scratch/err")"
    rm "$repo/$new"
}

refuses 2  "$open" "  [ct/1]=$a" ')' "$labs" ')'
refuses 2  "$open" "     [ct/1]=$a" ')' "$labs" ')'
refuses 2  "$open" "    [ct/1]=$a  # mine" ')' "$labs" ')'
refuses 2  "$open" "    [ct/1]=\"$a\"" ')' "$labs" ')'
refuses 2  "$open" "    [ct/1]=\$x" ')' "$labs" ')'
refuses 2  "$open" "    [ct/1]=$a )" "$labs" ')'
refuses 5  "$open" "    [ct/1]=$a" ')' "$labs" '  [ct-lab]=ct/1' ')'
refuses 5  "$open" "    [ct/1]=$a" ')' "$labs" '    [ct-lab]=ct/1 # x' ')'
refuses 4  "$open" "    [ct/1]=$a" ')' "IRIS_ENV_DIGESTS[ct/2]=$a" "$labs" ')'
refuses 6  "$open" "    [ct/1]=$a" ')' "$labs" ')' 'IRIS_LAB_ENVS+=([x]=ct/1)'
refuses 1  'IRIS_LAB_ENVS[x]=ct/1' "$open" "    [ct/1]=$a" ')' "$labs" ')'
refuses 4  "$open" "    [ct/1]=$a" ')' "$open" ')' "$labs" ')'
refuses 3  "$open" "    [ct/1]=$a" "    [ct/1]=$b" ')' "$labs" ')'
refuses 6  "$open" ')' "$labs" '    [x]=ct/1' '' '    [x]=ct/2' ')'
refuses 3  "$open" "    [ct/1]=$a" "$labs" ')'
refuses 3  "$labs" ')' "$open" "    [ct/1]=$a"

# An ignored copy that would be refused never counts; the tree passed above
# with workflows/junk/lib/katana.sh's padded line in it.
[ -f "$repo/workflows/junk/lib/katana.sh" ] || fail "the ignored copy is gone"

# --- one version's questions and each version's first commit (#278) ---
# author, digest and ref <env>/<n> [<commit> | -] on lib/katana.sh's map,
# HEAD's here: ct/1 the org's digest, ct/2 unpublished, ct/3 an author's
# container, ct/9 not in the map; at a commit, in the working tree with an
# uncommitted edit, on standard input, at a commit before the map (exit 3)
# and bad usage (exit 2). Then history [<commit>] over commits that add
# versions and publish them, and a side commit with a padded line, which
# is refused rather than counted.
org_ref="ghcr.io/unsw-restech/iris-env@$a"
printf '%s\n' "$b" > "$scratch/b.out"
printf '%s\n' "$a" > "$scratch/a.out"
printf '%s\n' "$c" > "$scratch/c.out"
printf '%s\n' "$author" > "$scratch/author.out"
printf '%s\n' "$org_ref" > "$scratch/org-ref.out"
# says <text>: the last run's stderr holds <text>.
says() { command grep -qF -- "$1" "$scratch/err" || fail "stderr doesn't say '$1': $(cat "$scratch/err")"; }

#      stdin          expected stdout           status  args
rruns  /dev/null      "$scratch/empty"          0       author ct/3 HEAD
rruns  /dev/null      "$scratch/empty"          4       author ct/1 HEAD
rruns  /dev/null      "$scratch/empty"          4       author ct/2 HEAD
rruns  /dev/null      "$scratch/empty"          4       author ct/9 HEAD
says "ct/9 is not in lib/katana.sh's digest map"
rruns  /dev/null      "$scratch/b.out"          0       digest ct/3 HEAD
rruns  /dev/null      "$scratch/a.out"          0       digest ct/1 HEAD
rruns  /dev/null      "$scratch/empty"          4       digest ct/2 HEAD
says "ct/2 is not published yet"
rruns  /dev/null      "$scratch/empty"          4       digest ct/9 HEAD
says "ct/9 is not in lib/katana.sh's digest map"
rruns  /dev/null      "$scratch/author.out"     0       ref ct/3 HEAD
rruns  /dev/null      "$scratch/org-ref.out"    0       ref ct/1 HEAD
rruns  /dev/null      "$scratch/empty"          4       ref ct/2 HEAD
says "ct/2 is not published yet"
rruns  /dev/null      "$scratch/empty"          4       ref ct/9 HEAD
says "ct/9 is not in lib/katana.sh's digest map"
rruns  "$repo/$seg"   "$scratch/author.out"     0       ref ct/3 -
rruns  "$repo/$seg"   "$scratch/empty"          4       ref ct/2 -
rruns  /dev/null      "$scratch/empty"          3       digest ct/1 "$before_map"
rruns  /dev/null      "$scratch/empty"          2       author
rruns  /dev/null      "$scratch/empty"          2       digest ct/1 HEAD extra
rruns  /dev/null      "$scratch/empty"          2       ref ct/1 no-such-commit
rruns  /dev/null      "$scratch/empty"          2       ref --all

# The working tree, an uncommitted edit included: ct/9 now an author's
# container in lib/katana.sh, which HEAD doesn't hold.
cp "$repo/lib/katana.sh" "$scratch/lib.head"
digest_map "$repo/lib/katana.sh" "ct/1=$a" ct/2=unpublished "ct/3=$author" "ct/9=$author" || fail "digest_map failed"
rruns  /dev/null      "$scratch/empty"          0       author ct/9
rruns  /dev/null      "$scratch/b.out"          0       digest ct/9
rruns  /dev/null      "$scratch/author.out"     0       ref ct/9
rruns  /dev/null      "$scratch/org-ref.out"    0       ref ct/1
rruns  /dev/null      "$scratch/empty"          4       ref ct/9 HEAD
cp "$scratch/lib.head" "$repo/lib/katana.sh"

# history: ct/1 to ct/3 from the maps commit; ct/4 added unpublished in
# one commit; ct/2 and ct/4 published in the next, and ct/5 added as an
# author's. One line each time a version first holds a value, in commit
# order, then the map's.
maps="$(git -C "$repo" log --format=%H -1 -- lib/katana.sh)"
digest_map "$repo/lib/katana.sh" "ct/1=$a" ct/2=unpublished "ct/3=$author" ct/4=unpublished || fail "digest_map failed"
gitc commit -q -am "ct/4"
added="$(git -C "$repo" rev-parse HEAD)"
digest_map "$repo/lib/katana.sh" "ct/1=$a" "ct/2=$c" "ct/3=$author" "ct/4=$c" "ct/5=$author" || fail "digest_map failed"
gitc commit -q -am "published"
published="$(git -C "$repo" rev-parse HEAD)"
printf '%s\t%s\t%s\n' ct/1 "$maps" "$a" ct/2 "$maps" unpublished ct/3 "$maps" "$author" \
    ct/4 "$added" unpublished \
    ct/2 "$published" "$c" ct/4 "$published" "$c" ct/5 "$published" "$author" > "$scratch/history"
head -n 4 "$scratch/history" > "$scratch/history.added"
rruns  /dev/null      "$scratch/history"        0       history
rruns  /dev/null      "$scratch/history"        0       history HEAD
rruns  /dev/null      "$scratch/history.added"  0       history "$added"
rruns  /dev/null      "$scratch/empty"          2       history no-such-commit
rruns  /dev/null      "$scratch/empty"          2       history HEAD extra
# History from a commit with no lib/katana.sh is empty.
rruns  /dev/null      "$scratch/empty"          0       history "$before_map"
# A commit whose lib/katana.sh holds no map adds nothing, and the history
# goes on past it: a repo of its own, its first commit lib/katana.sh with
# the map's lines dropped, its second the map back.
nomap="$scratch/nomap"
git init -q "$nomap"
git -C "$nomap" config core.autocrlf false
mkdir -p "$nomap/bin" "$nomap/lib"
cp bin/digest-map "$nomap/bin/"
sed '/^declare -gA IRIS_ENV_DIGESTS=($/,/^)$/d' "$repo/lib/katana.sh" > "$nomap/lib/katana.sh"
command grep -qxF "$open" "$nomap/lib/katana.sh" && fail "the no-map fixture still holds a map"
git -C "$nomap" add -A
git -C "$nomap" -c user.name=t -c user.email=t@example.org commit -q -m "no map"
cp "$repo/lib/katana.sh" "$nomap/lib/katana.sh"
git -C "$nomap" -c user.name=t -c user.email=t@example.org commit -q -am "map"
mapped="$(git -C "$nomap" rev-parse HEAD)"
printf '%s\t%s\t%s\n' ct/1 "$mapped" "$a" ct/2 "$mapped" "$c" ct/3 "$mapped" "$author" \
    ct/4 "$mapped" "$c" ct/5 "$mapped" "$author" > "$scratch/history.nomap"
"$nomap/bin/digest-map" history > "$scratch/got" 2> "$scratch/err" ||
    fail "history past a commit with no map exited $?: $(cat "$scratch/err")"
cmp -s "$scratch/got" "$scratch/history.nomap" ||
    { fail "history past a commit with no map printed:"; sed 's/^/  /' "$scratch/got"; }

# A padded line, which bash reads, can't count as ct/6's first appearance:
# the commit holding it is refused, naming the commit and the line.
sed -i "s|^    \[ct/5\]=$author\$|    [ct/5]=$author\n  [ct/6]=$a|" "$repo/lib/katana.sh"
gitc commit -q -am "padded"
padded="$(git -C "$repo" rev-parse HEAD)"
rruns  /dev/null      "$scratch/empty"          1       history
says "lib/katana.sh at ${padded:0:12} line $(command grep -nxF "  [ct/6]=$a" "$repo/lib/katana.sh" | cut -d: -f1)"

# set and remove (#279), on a file in place and on standard input: an
# existing key and a new one in each table, a key absent from the table
# removed as a no-op, CRLF lines kept CRLF and a last line with no newline
# kept so; a file entries would refuse refused alike, untouched; the table
# written missing (exit 3); and bad usage (exit 2).
# The file both tables' writes start from, with a blank and a comment line,
# and what each write makes of it.
text "$scratch/w" '# w' "$open" "    [ct/1]=$a" '' "    [ct/3]=$author" ')' \
    "$labs" '    # a comment' '    [ct-lab]=ct/1' ')'
text "$scratch/w.d-set" '# w' "$open" "    [ct/1]=$b" '' "    [ct/3]=$author" ')' \
    "$labs" '    # a comment' '    [ct-lab]=ct/1' ')'
text "$scratch/w.d-new" '# w' "$open" "    [ct/1]=$a" '' "    [ct/3]=$author" '    [ct/4]=unpublished' ')' \
    "$labs" '    # a comment' '    [ct-lab]=ct/1' ')'
text "$scratch/w.d-rm" '# w' "$open" "    [ct/1]=$a" '' ')' \
    "$labs" '    # a comment' '    [ct-lab]=ct/1' ')'
text "$scratch/w.l-set" '# w' "$open" "    [ct/1]=$a" '' "    [ct/3]=$author" ')' \
    "$labs" '    # a comment' '    [ct-lab]=ct/3' ')'
text "$scratch/w.l-new" '# w' "$open" "    [ct/1]=$a" '' "    [ct/3]=$author" ')' \
    "$labs" '    # a comment' '    [ct-lab]=ct/1' '    [mri-lab]=mr/2' ')'
text "$scratch/w.l-rm" '# w' "$open" "    [ct/1]=$a" '' "    [ct/3]=$author" ')' \
    "$labs" '    # a comment' ')'
for f in w w.d-set w.d-new w.d-rm w.l-set w.l-new w.l-rm; do
    crlf "$scratch/$f" "$scratch/$f.crlf"
    chop "$scratch/$f" "$scratch/$f.end"
    chop "$scratch/$f.crlf" "$scratch/$f.crlf.end"
done

# edits <input> <expected> <args>...: bin/digest-map <args>, with FILE
# standing for the file, writes <expected> over a copy of <input> in place,
# printing nothing, and, with FILE as "-", prints <expected> from <input>
# on standard input; both exit 0.
edits() {
    local name="$1" in="$scratch/$1" want="$scratch/$2" copy="$scratch/edit" got="$scratch/got" rc arg
    local -a args=() piped=()
    shift 2
    for arg in "$@"; do
        [ "$arg" = FILE ] && { args+=("$copy"); piped+=(-); continue; }
        args+=("$arg") piped+=("$arg")
    done
    cp "$in" "$copy"
    bin/digest-map "${args[@]}" > "$got" 2> "$scratch/err"
    rc=$?
    [ "$rc" = 0 ] || fail "$* on $name in place exited $rc: $(cat "$scratch/err")"
    [ ! -s "$got" ] || fail "$* on $name in place printed: $(cat "$got")"
    cmp -s "$copy" "$want" || { fail "$* on $name in place wrote:"; od -c "$copy" | sed 's/^/  /'; }
    bin/digest-map "${piped[@]}" < "$in" > "$got" 2> "$scratch/err"
    rc=$?
    [ "$rc" = 0 ] || fail "$* on $name's standard input exited $rc: $(cat "$scratch/err")"
    cmp -s "$got" "$want" || { fail "$* on $name's standard input printed:"; od -c "$got" | sed 's/^/  /'; }
}

for s in "" .crlf .end .crlf.end; do
    edits w$s  w.d-set$s  set FILE digests ct/1 "$b"
    edits w$s  w.d-new$s  set FILE digests ct/4 unpublished
    edits w$s  w.d-rm$s   remove FILE digests ct/3
    edits w$s  w.l-set$s  set FILE labs ct-lab ct/3
    edits w$s  w.l-new$s  set FILE labs mri-lab mr/2
    edits w$s  w.l-rm$s   remove FILE labs ct-lab
    edits w$s  w$s        remove FILE digests ct/9
    edits w$s  w$s        remove FILE labs ct/1
    edits w$s  w$s        set FILE digests ct/1 "$a"
done

# untouched <input> <status> <args>...: as edits, but exits <status>, with
# FILE in place left as <input> and nothing printed either way; a refusal
# (1) names the file and the line, a missing table (3) the file.
untouched() {
    local in="$scratch/$1" status="$2" copy="$scratch/edit" got="$scratch/got" rc arg
    local -a args=() piped=()
    shift 2
    for arg in "$@"; do
        [ "$arg" = FILE ] && { args+=("$copy"); piped+=(-); continue; }
        args+=("$arg") piped+=("$arg")
    done
    cp "$in" "$copy"
    bin/digest-map "${args[@]}" > "$got" 2> "$scratch/err"
    rc=$?
    [ "$rc" = "$status" ] || fail "$* on ${in##*/} in place exited $rc, not $status: $(cat "$scratch/err")"
    [ ! -s "$got" ] || fail "$* on ${in##*/} in place printed: $(cat "$got")"
    cmp -s "$copy" "$in" || fail "$* on ${in##*/} in place changed the file"
    case "$status" in
        1) command grep -qF "$copy line " "$scratch/err" || fail "$* on ${in##*/} doesn't name its file and line: $(cat "$scratch/err")" ;;
        3) command grep -qF "$copy" "$scratch/err" || fail "$* on ${in##*/} doesn't name its file: $(cat "$scratch/err")" ;;
    esac
    bin/digest-map "${piped[@]}" < "$in" > "$got" 2> "$scratch/err"
    rc=$?
    [ "$rc" = "$status" ] || fail "$* on ${in##*/}'s standard input exited $rc, not $status: $(cat "$scratch/err")"
    [ ! -s "$got" ] || fail "$* on ${in##*/}'s standard input printed: $(cat "$got")"
}

# Refused as entries refuses them, whichever table is written.
text "$scratch/w.padded" "$open" "  [ct/1]=$a" ')' "$labs" ')'
text "$scratch/w.twice" "$open" ')' "$labs" '    [x]=ct/1' '    [x]=ct/2' ')'
text "$scratch/w.after" "$open" ')' "$labs" ')' 'IRIS_LAB_ENVS[x]=ct/1'
text "$scratch/w.unclosed" "$labs" ')' "$open" "    [ct/1]=$a"
for f in w.padded w.twice w.after w.unclosed; do
    untouched "$f"    1  set FILE digests ct/1 "$b"
    untouched "$f"    1  remove FILE labs x
done
# The table written is missing; the other one isn't needed.
text "$scratch/w.no-labs" "$open" "    [ct/1]=$a" ')'
text "$scratch/w.no-labs.set" "$open" "    [ct/1]=$b" ')'
untouched w.no-labs   3  set FILE labs ct-lab ct/1
untouched w.no-labs   3  remove FILE labs ct-lab
edits     w.no-labs   w.no-labs.set  set FILE digests ct/1 "$b"
# Bad usage: a table, key or value outside the grammar, an argument too
# many or too few, or no such file.
untouched w   2  set FILE maps ct/1 "$b"
untouched w   2  set FILE digests 'ct 1' "$b"
untouched w   2  set FILE digests ct/1 "\"$b\""
untouched w   2  set FILE digests ct/1 ''
untouched w   2  set FILE digests ct/1
untouched w   2  remove FILE digests ct/1 "$b"
untouched w   2  remove FILE digests
rruns /dev/null "$scratch/empty" 2 set "$scratch/no-such-file" digests ct/1 "$b"

# A write in place goes to a file beside <file> renamed over it, so a
# write killed halfway leaves <file> whole: <file> keeps its mode, and
# nothing else is left in its folder.
mkdir "$scratch/beside"
cp "$scratch/w" "$scratch/beside/w"
chmod 640 "$scratch/beside/w"
bin/digest-map set "$scratch/beside/w" digests ct/1 "$b" 2> "$scratch/err" || fail "set in place failed: $(cat "$scratch/err")"
cmp -s "$scratch/beside/w" "$scratch/w.d-set" || fail "set in place wrote another file"
[ "$(stat -c %a "$scratch/beside/w")" = 640 ] || fail "set in place made the file's mode $(stat -c %a "$scratch/beside/w")"
[ "$(ls -A "$scratch/beside")" = w ] || fail "set in place left beside the file: $(ls -A "$scratch/beside")"

# --value <value> (the review's S1): author, digest and ref answer as if
# lib/katana.sh's map gave the version <value>, for a container named on
# the command line, which no map need hold yet; a value outside the
# grammar is bad usage.
#      stdin          expected stdout           status  args
rruns  /dev/null      "$scratch/empty"          0       author ct/7 --value "$author"
rruns  /dev/null      "$scratch/empty"          4       author ct/7 --value "$a"
rruns  /dev/null      "$scratch/empty"          4       author ct/7 --value unpublished
rruns  /dev/null      "$scratch/b.out"          0       digest ct/7 --value "$author"
rruns  /dev/null      "$scratch/a.out"          0       digest ct/7 --value "$a"
rruns  /dev/null      "$scratch/empty"          4       digest ct/7 --value unpublished
says "ct/7 is not published yet"
rruns  /dev/null      "$scratch/author.out"     0       ref ct/7 --value "$author"
rruns  /dev/null      "$scratch/org-ref.out"    0       ref ct/1 --value "$a"
rruns  /dev/null      "$scratch/empty"          2       author ct/7 --value "\"$author\""
rruns  /dev/null      "$scratch/empty"          2       author ct/7 --value "$author x"
rruns  /dev/null      "$scratch/empty"          2       author ct/7 --value
rruns  /dev/null      "$scratch/empty"          2       author ct/7 --value "$author" HEAD

# registry (S8): IRIS_ENV_REGISTRY, where IRIS's package keeps every
# version, as lib/katana.sh defines it.
printf '%s\n' "${org_ref%@*}" > "$scratch/registry.out"
rruns  /dev/null      "$scratch/registry.out"   0       registry
rruns  /dev/null      "$scratch/empty"          2       registry HEAD

# --file <file> and --table <table> (S5, P3): entries of <file> alone,
# lib/katana.sh or a library copy, and of <table> alone. --file reads
# that file alone, so a copy it would refuse doesn't matter; a commit
# without <file> is a missing table, exit 3.
command grep -P '^lib/katana.sh\t[0-9]+\tdigests\t' "$scratch/head.entries" > "$scratch/lib-digests.entries"
command grep -P '^workflows/seg/lib/katana.sh\t[0-9]+\tlabs\t' "$scratch/crlf.entries" > "$scratch/seg-labs.entries"
command grep -P '^lib/katana.sh\t' "$scratch/head.entries" > "$scratch/lib.entries"
git -C "$repo" show "$maps:lib/katana.sh" > "$scratch/lib.maps"
cp "$repo/lib/katana.sh" "$scratch/lib.now"
cp "$scratch/lib.maps" "$repo/lib/katana.sh"
text "$repo/$new" "$open" "  [ct/1]=$a" ')' "$labs" ')'
#      stdin          expected stdout                 status  args
rruns  /dev/null      "$scratch/lib-digests.entries"  0       entries --file lib/katana.sh --table digests "$maps"
rruns  /dev/null      "$scratch/lib-digests.entries"  0       entries --table digests --file lib/katana.sh "$maps"
rruns  /dev/null      "$scratch/seg-labs.entries"     0       entries --table labs --file "$seg" HEAD
rruns  /dev/null      "$scratch/lib.entries"          0       entries --file lib/katana.sh
rruns  /dev/null      "$scratch/empty"                1       entries --table digests
says "$new line 2"
rruns  /dev/null      "$scratch/empty"                3       entries --file workflows/none/lib/katana.sh HEAD
says "workflows/none/lib/katana.sh"
rruns  /dev/null      "$scratch/empty"                2       entries --file README.md HEAD
rruns  /dev/null      "$scratch/empty"                2       entries --file lib/katana.sh -
rruns  /dev/null      "$scratch/empty"                2       entries --table maps HEAD
rruns  /dev/null      "$scratch/empty"                2       entries --file
rm "$repo/$new"
cp "$scratch/lib.now" "$repo/lib/katana.sh"
