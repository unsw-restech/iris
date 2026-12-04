# The table helpers, sourced from the repo root by every test that gives a
# scratch copy of lib/katana.sh a digest map or a lab table of its own, and
# by every test that copies lib/katana.sh, through katana_copy. They read
# and write the tables through bin/digest-map alone (#285), so a fixture's
# tables are written the way the module reads them. The site helpers,
# site_tree and expect, are tests/bin/lib.sh's.

# This clone's digest map tool, found from here, since the helpers may run
# from a scratch tree that has none.
_DIGEST_MAP_TOOL="$(readlink -f "$(dirname "${BASH_SOURCE[0]}")/../../bin/digest-map")"

# katana_copy <dest>: copies lib/katana.sh, from the current folder, to
# <dest>, a file or a folder, as bin/digest-map pin writes it: each digest
# map line naming an author's container as its digest alone, as main
# always pins it. An author's pull request names its container there, and
# a fixture copied from that as it is tests the branch's map, not main's:
# two of tests/bin/test_check_passed.sh's pre-push cases failed on author
# branches that way (5ff5995, then #201's ad7d228). It returns 1 if the
# copy fails, as with a table missing or a line bin/digest-map refuses.
katana_copy() {
    local dest="$1"
    [ -d "$dest" ] && dest="${dest%/}/katana.sh"
    cp lib/katana.sh "$dest" || return 1
    # Written over the copy, which keeps lib/katana.sh's mode, as cp alone did.
    "$_DIGEST_MAP_TOOL" pin < lib/katana.sh > "$dest"
}

# digest_map <file> [--tools <env>/<n>] [<env>/<n>=<value>]...: sets the
# digest map (IRIS_ENV_DIGESTS) in <file>, a scratch copy of lib/katana.sh,
# to exactly the entries given, in the order given, and with --tools sets
# IRIS_TOOLS_ENV_VERSION to <env>/<n>. It removes each entry the map holds
# and sets each given, through bin/digest-map, which writes each as a
# "    [<env>/<n>]=<value>" line, and leaves the rest of the file alone. If
# bin/digest-map can't read <file>'s tables (a line it refuses, either
# table missing or unclosed), an entry isn't <key>=<value> with a key and
# value bin/digest-map takes, with --tools the tools version line isn't
# there, or the map doesn't end up holding exactly what was asked, it
# prints why, naming <file>, and returns 1, leaving <file> as it was, so
# no fixture keeps the real map's versions by mistake.
digest_map() {
    local file="$1" tools=""
    shift
    if [ "${1-}" = --tools ]; then tools="$2"; shift 2; fi
    _table_write digest_map "$file" digests "$tools" "$@"
}

# digest_map_add <file> <env>/<n>=<value>: adds "    [<env>/<n>]=<value>"
# as the first entry of <file>'s digest map, keeping the rest in their
# order, and fails as digest_map does, naming <file>; a key the map already
# holds fails too, since the map can't hold it twice.
digest_map_add() {
    local file="$1" old
    old="$(_table_entries digest_map_add "$file" digests)" || { echo "$old"; return 1; }
    local -a entries=()
    [ -z "$old" ] || mapfile -t entries <<< "$old"
    _table_write digest_map_add "$file" digests "" "$2" "${entries[@]}"
}

# lab_table <file> [<lab>=<env>/<n>]...: sets the lab table (IRIS_LAB_ENVS)
# in <file>, a scratch copy of lib/katana.sh, to exactly the entries given,
# in the order given, as digest_map sets the digest map, and fails as it
# does, naming <file>, so no fixture keeps the real table's labs by
# mistake.
lab_table() {
    local file="$1"
    shift
    _table_write lab_table "$file" labs "" "$@"
}

# _table_write <caller> <file> <table> <tools> [<key>=<value>]...: the core
# of the helpers above. On a copy of <file> it removes every entry of
# <table> ("digests" or "labs"), sets each entry given, in order, and, if
# <tools> isn't empty, sets IRIS_TOOLS_ENV_VERSION to it, then checks the
# table holds exactly the entries given and writes the copy over <file>.
# On any failure it prints why, naming <caller>, <file> and, for an entry
# bin/digest-map won't set, the entry, and returns 1 with <file> unwritten.
_table_write() {
    local caller="$1" file="$2" table="$3" tools="$4" copy="$2.table" old
    shift 4
    old="$(_table_entries "$caller" "$file" "$table")" || { echo "$old"; return 1; }
    if [ -n "$tools" ] && ! grep -q '^IRIS_TOOLS_ENV_VERSION=' "$file"; then
        echo "$caller: $file has no IRIS_TOOLS_ENV_VERSION= line to set"
        return 1
    fi
    cp -p "$file" "$copy" || return 1
    if ! _table_build "$caller" "$file" "$copy" "$table" "$tools" "$old" "$@"; then
        rm -f "$copy" "$copy.tools"
        return 1
    fi
    mv "$copy" "$file"
}

# _table_build <caller> <file> <copy> <table> <tools> <old> [<key>=<value>]...:
# _table_write's edits, on <copy> of <file>, whose <table> holds <old>'s
# "<key>=<value>" lines; on any failure it prints why, as _table_write
# says, and returns 1, leaving <copy> for _table_write to remove.
_table_build() {
    local caller="$1" file="$2" copy="$3" table="$4" tools="$5" old="$6" e key got noun
    shift 6
    [ "$table" = digests ] && noun="digest map" || noun="lab table"
    while IFS= read -r e; do
        [ -z "$e" ] || "$_DIGEST_MAP_TOOL" remove "$copy" "$table" "${e%%=*}" ||
            { echo "$caller: bin/digest-map couldn't remove $file's ${e%%=*}"; return 1; }
    done <<< "$old"
    for e in "$@"; do
        key="${e%%=*}"
        if [ "$key" = "$e" ] || ! "$_DIGEST_MAP_TOOL" set "$copy" "$table" "$key" "${e#*=}" 2> /dev/null; then
            echo "$caller: '$e' for $file isn't <key>=<value> with a key and value bin/digest-map sets"
            return 1
        fi
    done
    if [ -n "$tools" ]; then
        TOOLS_="$tools" awk '/^IRIS_TOOLS_ENV_VERSION=/ { print "IRIS_TOOLS_ENV_VERSION=" ENVIRON["TOOLS_"]; next } { print }' \
            "$copy" > "$copy.tools" && mv "$copy.tools" "$copy" || return 1
    fi
    got="$(_table_entries "$caller" "$copy" "$table")" || { echo "$got"; return 1; }
    [ "$got" = "$(printf '%s\n' "$@")" ] || { echo "$caller: $file's $noun isn't the entries given: $*"; return 1; }
    [ -z "$tools" ] || grep -qxF "IRIS_TOOLS_ENV_VERSION=$tools" "$copy" ||
        { echo "$caller: $file's tools version isn't $tools"; return 1; }
}

# _table_entries <caller> <file> <table>: <file>'s <table> entries, as
# bin/digest-map entries lists them, one "<key>=<value>" line each in the
# table's order, or, if bin/digest-map can't read <file>'s tables, why,
# naming <caller> and <file>, and returns 1.
_table_entries() {
    local caller="$1" file="$2" table="$3" out k v
    # bin/digest-map prints nothing on standard output when it fails, and
    # nothing on standard error when it doesn't.
    if ! out="$("$_DIGEST_MAP_TOOL" entries --table "$table" - 2>&1 < "$file")"; then
        echo "$caller: bin/digest-map can't read $file's tables:"
        sed 's/^/  /' <<< "$out"
        return 1
    fi
    [ -n "$out" ] || return 0
    while IFS=$'\t' read -r _ _ _ k v; do
        echo "$k=$v"
    done <<< "$out"
}
