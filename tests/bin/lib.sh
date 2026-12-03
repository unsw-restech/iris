# Sourced from the repo root by the fixture tests of bin/check's site
# checks, which build scratch trees each holding a copy of bin/check, which
# checks the tree it sits in, by every test that gives a scratch copy of
# lib/katana.sh a digest map or a lab table of its own, and by every test
# that copies lib/katana.sh, through katana_copy. The table helpers read
# and write the tables through bin/digest-map alone (#285), so a fixture's
# tables are written the way the module reads them.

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

# expect <pass|fail> <tree> <check name>: runs <tree>/bin/check on the
# checks whose name holds <check name>, and prints the tree's name and the
# output if the verdict isn't the one wanted. A failure must be that
# check's own, and named again on the run's last line, FAILED: <names>.
expect() {
    local want="$1" tree="$2" name="$3" out rc
    out="$("$tree/bin/check" "$name" 2>&1)"
    rc=$?
    if [ "$want" = pass ] && [ "$rc" != 0 ]; then
        echo "${tree##*/}: failed, expected a pass"
    elif [ "$want" = fail ] && { [ "$rc" != 1 ] || ! grep -qF -- "$name" <<< "$(grep '^FAIL: ' <<< "$out")"; }; then
        echo "${tree##*/}: passed (exit $rc), expected a failure"
    elif [ "$want" = fail ] && ! grep -qF -- "$name" <<< "$(tail -n1 <<< "$out" | grep '^FAILED: ')"; then
        echo "${tree##*/}: its last line doesn't name the failed check: $(tail -n1 <<< "$out")"
    else
        return 0
    fi
    echo "$out" | sed 's/^/  /'
}

# site_tree <tree> [<slug>:<lab>:<tier>]...: a site in <tree> that passes
# bin/check's site rules, as a git repo with every file added, holding a
# copy of bin/check, the Avoid-word list it reads (.githooks/avoid-names) and
#   - index.html: a lab tile per lab, linking #<lab> and counting its
#     active and planned workflows, then a lab section (id="<lab>") per lab,
#     in the order given, holding a card per workflow whose status label
#     follows its tier; an unmaintained workflow has no card
#   - workflows/<slug>/index.html per workflow, its breadcrumb linking its
#     lab, with the unmaintained-banner if it is unmaintained
#   - guide/ and contribute/ pages; every page has the same logo
#   - CONTRIBUTING.md: a tier table row per tier given, and a line citing
#     a job for each active workflow
#   - README.md: a repo map naming bin/ and, with a workflow,
#     workflows/<workflow>/
# <tier> is active (Run and verified), planned or unmaintained. A test then breaks the part its rule
# reads; a rule that reads git's index needs git -C <tree> add -A after.
site_tree() {
    local tree="$1" spec slug lab tier t list planned active labs=()
    shift
    local -A title=([active]="Run and verified" [planned]=Planned [unmaintained]=Unmaintained)
    local -A status=([active]=Active [planned]=Planned)
    mkdir -p "$tree/bin" "$tree/guide" "$tree/contribute" "$tree/.githooks"
    cp bin/check "$tree/bin/check"
    cp .githooks/avoid-names .githooks/avoid-names.pl "$tree/.githooks/"
    for spec in "$@"; do
        IFS=: read -r slug lab tier <<< "$spec"
        [[ " ${labs[*]} " == *" $lab "* ]] || labs+=("$lab")
        mkdir -p "$tree/workflows/$slug"
        {
            echo '<nav><a href="../../"><span class="nav-logo-text">UNSW IRIS</span></a></nav>'
            echo "<div class=\"breadcrumb\"><a href=\"../../\">IRIS</a> / <a href=\"../../#$lab\">$lab</a> / $slug</div>"
            [ "$tier" != unmaintained ] ||
                echo '<div class="unmaintained-banner"><strong>Unmaintained.</strong> This workflow cannot be run.</div>'
            echo "<h1 class=\"wf-title\">$slug</h1>"
        } > "$tree/workflows/$slug/index.html"
    done
    {
        echo '<nav><a href="./"><span class="nav-logo-text">UNSW IRIS</span></a></nav>'
        echo '<section id="workflows">'
        echo '  <div class="lab-tiles">'
        for t in "${labs[@]}"; do
            active=0; planned=0
            for spec in "$@"; do
                IFS=: read -r slug lab tier <<< "$spec"
                [ "$lab" = "$t" ] || continue
                [ "$tier" != active ] || active=$((active + 1))
                [ "$tier" != planned ] || planned=$((planned + 1))
            done
            echo "    <a href=\"#$t\" class=\"lab-tile\">"
            echo "      <span class=\"lab-tile-name\">$t</span>"
            echo "      <span class=\"lab-tile-counts\">$active active · $planned planned</span>"
            echo '    </a>'
        done
        echo '  </div>'
        for t in "${labs[@]}"; do
            echo "  <div class=\"lab\" id=\"$t\">"
            for spec in "$@"; do
                IFS=: read -r slug lab tier <<< "$spec"
                [ "$lab" = "$t" ] && [ "$tier" != unmaintained ] || continue
                planned=""; [ "$tier" != planned ] || planned=" planned"
                echo "    <a href=\"workflows/$slug/\" class=\"workflow-card$planned\">"
                echo "      <div class=\"card-name\">$slug</div>"
                echo "      <span><span class=\"status-dot$planned\"></span> ${status[$tier]}</span>"
                echo '    </a>'
            done
            echo '  </div>'
        done
        echo '</section>'
    } > "$tree/index.html"
    for t in guide contribute; do
        printf '%s\n' '<nav><a href="../"><span class="nav-logo-text">UNSW IRIS</span></a></nav>' "<h1>$t</h1>" \
            > "$tree/$t/index.html"
    done
    {
        printf '%s\n' '| Tier | Workflows | What exists |' '|---|---|---|'
        for t in active planned unmaintained; do
            list=""
            for spec in "$@"; do
                IFS=: read -r slug lab tier <<< "$spec"
                [ "$tier" != "$t" ] || list+="${list:+, }\`$slug\`"
            done
            [ -z "$list" ] || echo "| **${title[$t]}** | $list | Page |"
        done
        echo
        for spec in "$@"; do
            IFS=: read -r slug lab tier <<< "$spec"
            [ "$tier" != active ] || echo "\`$slug\` ran from the system OnDemand (job 1001)."
        done
    } > "$tree/CONTRIBUTING.md"
    {
        printf '%s\n' '# IRIS' '' '| Path | What it holds |' '|---|---|' '| `bin/` | Tools |'
        [ $# = 0 ] || echo '| `workflows/<workflow>/` | A workflow |'
    } > "$tree/README.md"
    git init -q "$tree"
    git -C "$tree" add -A
}
