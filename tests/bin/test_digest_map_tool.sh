#!/bin/bash
# bin/digest-map, the reader of the digest map's text form (#266):
# list, list --authors and pin run on fixture texts on standard input,
# each case checking stdout byte for byte and the exit status. The cases:
# an org digest, unpublished and an author's container; the org's own
# registry written in full, which is no author's; CRLF input and a last
# line with no newline; and no map or an unclosed map, refused with
# nothing on stdout and the input named on stderr, as is an entry bash
# reads that the tool can't, padded, with a trailing comment or set after
# the map (#274), while a blank or comment line in the map passes. A
# line that looks like a map line outside the map, such as the lab
# table's, is no entry. It
# covers lib/katana.sh's iris_is_author_env, which the tool sources.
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
    'declare -gA IRIS_LAB_ENVS=(' "    [ct-lab]=$author" ')'
text "$scratch/mixed.list" "ct/1	$a" 'ct/2	unpublished' "ct/3	$author"
text "$scratch/mixed.authors" "ct/3	$author"
text "$scratch/mixed.pinned" '# the digest map' "$open" \
    "    [ct/1]=$a" '    [ct/2]=unpublished' "    [ct/3]=$b" '    # not an entry' ')' \
    'declare -gA IRIS_LAB_ENVS=(' "    [ct-lab]=$author" ')'

# The org's own registry written in full is no author's container.
text "$scratch/org" "$open" "    [ct/1]=$org" ')'
text "$scratch/org.list" "ct/1	$org"
: > "$scratch/empty"

# CRLF input; and a last line with no newline, CRLF or not.
crlf "$scratch/mixed" "$scratch/crlf"
crlf "$scratch/mixed.pinned" "$scratch/crlf.pinned"
chop "$scratch/mixed" "$scratch/open-end"
chop "$scratch/mixed.pinned" "$scratch/open-end.pinned"
chop "$scratch/crlf" "$scratch/crlf-open-end"
chop "$scratch/crlf.pinned" "$scratch/crlf-open-end.pinned"

# No map; and a map with no closing ")".
text "$scratch/no-map" '# no map here' "    [ct/1]=$a"
text "$scratch/unclosed" "$open" "    [ct/1]=$author"

# A map entry bash reads that the tool can't, so list --authors would miss
# it (#274): a padded line, a trailing comment, and an entry set after the
# map. A blank line and a comment in the map are no entries to either.
text "$scratch/padded" "$open" "    [ct/1]=$a" "  [ct/2]=$author" ')'
text "$scratch/commented" "$open" "    [ct/1]=$a" "    [ct/2]=$author  # mine" ')'
text "$scratch/set-after" "$open" "    [ct/1]=$a" ')' "IRIS_ENV_DIGESTS[ct/2]=$author"
text "$scratch/added-after" "$open" "    [ct/1]=$a" ')' "IRIS_ENV_DIGESTS+=([ct/2]=$author)"
text "$scratch/blank" "$open" "    [ct/1]=$a" '' '  # a comment' ')'
text "$scratch/blank.list" "ct/1	$a"

# runs <input> <expected stdout> <expected status> <args>...: bin/digest-map
# <args> on <input> prints exactly <expected stdout>'s bytes and exits
# with <expected status>; a refusal (status 1) names its input on stderr.
runs() {
    local in="$1" want="$2" status="$3" got="$scratch/got" err="$scratch/err" rc
    shift 3
    bin/digest-map "$@" < "$scratch/$in" > "$got" 2> "$err"
    rc=$?
    [ "$rc" = "$status" ] || fail "$* on $in exited $rc, not $status: $(cat "$err")"
    cmp -s "$got" "$scratch/$want" ||
        { fail "$* on $in printed:"; od -c "$got" | sed 's/^/  /'; }
    [ "$status" != 1 ] || command grep -q 'standard input' "$err" ||
        fail "$* on $in's refusal doesn't name its input: $(cat "$err")"
}

#    input            expected stdout           status  args
runs mixed            mixed.list                0       list
runs mixed            mixed.authors             0       list --authors
runs mixed            mixed.pinned              0       pin
runs org              org.list                  0       list
runs org              empty                     0       list --authors
runs org              org                       0       pin
runs crlf             mixed.list                0       list
runs crlf             mixed.authors             0       list --authors
runs crlf             crlf.pinned               0       pin
runs open-end         mixed.list                0       list
runs open-end         open-end.pinned           0       pin
runs crlf-open-end    mixed.authors             0       list --authors
runs crlf-open-end    crlf-open-end.pinned      0       pin
runs no-map           empty                     1       list
runs no-map           empty                     1       list --authors
runs no-map           empty                     1       pin
runs unclosed         empty                     1       list
runs unclosed         empty                     1       list --authors
runs unclosed         empty                     1       pin
runs padded           empty                     1       list
runs padded           empty                     1       list --authors
runs padded           empty                     1       pin
runs commented        empty                     1       list --authors
runs commented        empty                     1       pin
runs set-after        empty                     1       list --authors
runs set-after        empty                     1       pin
runs added-after      empty                     1       list --authors
runs blank            blank.list                0       list
runs blank            blank                     0       pin
runs mixed            empty                     2       is-author
runs mixed            empty                     2       validate
runs mixed            empty                     2       list --all
runs mixed            empty                     2
