# The site helpers, sourced from the repo root by the fixture tests of
# bin/check's rules over the tree: site_tree builds a scratch site, and
# expect runs the rules over it. The table helpers are tests/bin/tables.sh's.

# This clone's bin/check, found from here.
_CHECK="$(readlink -f "$(dirname "${BASH_SOURCE[0]}")/../../bin/check")"

# expect <pass|fail> <tree> <check name>: runs this clone's
# bin/check --tree <tree> on the checks whose name holds <check name>, so
# the rules read <tree> and call this clone's tools, and prints the tree's
# name and the output if the verdict isn't the one wanted. A failure must
# be that check's own, and named again on the run's last line,
# FAILED: <names>.
expect() {
    local want="$1" tree="$2" name="$3" out rc
    out="$("$_CHECK" --tree "$tree" "$name" 2>&1)"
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
# bin/check's site rules, as a git repo with every file added, holding no
# bin/check and no tool, since expect runs this clone's (its bin/ is empty,
# for a test's own scripts), and
#   - index.html: a lab tile per lab, linking #<lab> and counting its
#     active and planned workflows, then a lab section (id="<lab>") per lab,
#     in the order given, holding a card per workflow whose status label
#     follows its tier; an unmaintained workflow has no card
#   - workflows/<slug>/index.html per workflow, its breadcrumb linking its
#     lab, with the unmaintained-banner if it is unmaintained
#   - guide/ and contribute/ pages; every page has the same logo
#   - CONTRIBUTING.md: a tier table row per tier given, and a line citing
#     a job for each active workflow
#   - README.md: a repo map naming guide/ and, with a workflow,
#     workflows/<workflow>/
# <tier> is active (Run and verified), planned or unmaintained. A test then breaks the part its rule
# reads; a rule that reads git's index needs git -C <tree> add -A after.
site_tree() {
    local tree="$1" spec slug lab tier t list planned active labs=()
    shift
    local -A title=([active]="Run and verified" [planned]=Planned [unmaintained]=Unmaintained)
    local -A status=([active]=Active [planned]=Planned)
    mkdir -p "$tree/bin" "$tree/guide" "$tree/contribute"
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
        printf '%s\n' '# IRIS' '' '| Path | What it holds |' '|---|---|' '| `guide/` | The guide |'
        [ $# = 0 ] || echo '| `workflows/<workflow>/` | A workflow |'
    } > "$tree/README.md"
    git init -q "$tree"
    git -C "$tree" add -A
}
