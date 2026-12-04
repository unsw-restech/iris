# bin/check's site concern, sourced by bin/check before every other
# concern file: the site model and the catalogue's rules over the tree.
# bin/check's header says how a rule is written and run.

# The site model: the catalogue's cards, the CONTRIBUTING tier table, the
# site's pages and the imaging forms, each parsed once here and queried as
# tab-separated lines by the rules below and by other concerns' rules (the
# link, form and library rules). A tree without a file has none of what it
# would hold.

# How a script: line opens the quoted heredoc that carries an imaging
# form's entry script, up to its end marker: the definition of an imaging
# form, read from the ERB source. lib/tests/imaging_form.rb's OPENER is the
# whole line as the form renders it, which the rendered-form checks need.
entry_opener="  cat > \"\$RUN_DIR/run.py\" <<'"

# Each catalogue card in index.html, in page order, as <slug> <lab>
# <status>: <lab> is the id of the <div class="lab" id="<lab>"> section
# holding it, which ends at the </div> indented as its opening tag ("-"
# outside every section, "?" in one with no id), and <status> is the label
# after its status-dot ("-" if it has none).
site_cards=$(tr -d '\r' 2>/dev/null < index.html | awk -v OFS='\t' '
    function flush() { if (slug != "") print slug, card_lab, (status == "" ? "-" : status); slug = "" }
    lab != "" && $0 == lab_end { lab = "" }
    /class="lab[" ]/ {
        lab_end = $0; sub(/<.*/, "</div>", lab_end)
        lab = $0
        if (!sub(/.* id="/, "", lab)) lab = "?"
        else sub(/".*/, "", lab)
    }
    match($0, /href="workflows\/[a-z0-9-]+\/"[^>]*class="workflow-card/) {
        flush()
        slug = $0; sub(/.*href="workflows\//, "", slug); sub(/\/".*/, "", slug)
        card_lab = (lab == "" ? "-" : lab); status = ""
    }
    slug != "" && status == "" && /class="status-dot/ {
        status = $0; sub(/.*status-dot[^>]*><\/span> */, "", status); sub(/<.*/, "", status)
    }
    END { flush() }')

# The id of each lab section in index.html, in page order.
site_labs=$(tr -d '\r' 2>/dev/null < index.html | awk '
    /class="lab[" ]/ { l = $0; if (sub(/.* id="/, "", l)) { sub(/".*/, "", l); print l } }')

# Each lab tile in index.html (class="lab-tile", which no card or section
# rule reads), in page order, as <id> <active> <planned>: <id> is the lab
# section its href="#<id>" links ("?" with no such href), and the counts
# are its lab-tile-counts span's "N active · M planned" ("-" "-" if it has
# none).
site_tiles=$(tr -d '\r' 2>/dev/null < index.html | awk -v OFS='\t' '
    function flush() { if (tile != "") print tile, active, planned; tile = "" }
    /class="lab-tile"/ {
        flush()
        tile = $0
        if (!sub(/.*href="#/, "", tile)) tile = "?"
        else sub(/".*/, "", tile)
        active = planned = "-"
    }
    tile != "" && active == "-" && match($0, /class="lab-tile-counts">[0-9]+ active · [0-9]+ planned</) {
        c = substr($0, RSTART, RLENGTH); sub(/.*">/, "", c)
        split(c, n, " "); active = n[1]; planned = n[4]
    }
    END { flush() }')

# Each workflow the CONTRIBUTING tier table lists, as <slug> <tier>.
site_tiers=$(tr -d '\r' 2>/dev/null < CONTRIBUTING.md | awk -F'|' -v OFS='\t' '/^\| \*\*/ {
    t = $2; gsub(/^ *\*\*|\*\* *$/, "", t)
    n = split($3, w, "`")
    for (i = 2; i <= n; i += 2) print w[i], t }')

# Each of the site's pages that exists: the landing page, the guide, the
# contribute page and every workflow page.
site_pages=$(for f in index.html guide/index.html contribute/index.html workflows/*/index.html; do
    [ -f "$f" ] && echo "$f"
done)

# Each imaging form (GLOSSARY.md): a workflows/*/form.yml.erb whose script
# carries its entry script in a heredoc, a line starting entry_opener. The
# rendered-form checks hold the rest of what its script must hold.
site_imaging_forms=$(for f in workflows/*/form.yml.erb; do
    [ -f "$f" ] && tr -d '\r' < "$f" | awk -v p="$entry_opener" 'index($0, p) == 1 { f = 1 } END { exit !f }' && echo "$f"
done)

cards() { [ -z "$site_cards" ] || printf '%s\n' "$site_cards"; }
labs() { [ -z "$site_labs" ] || printf '%s\n' "$site_labs"; }
tiles() { [ -z "$site_tiles" ] || printf '%s\n' "$site_tiles"; }
tiers() { [ -z "$site_tiers" ] || printf '%s\n' "$site_tiers"; }
pages() { [ -z "$site_pages" ] || printf '%s\n' "$site_pages"; }
workflow_pages() { pages | grep '^workflows/'; }
imaging_forms() { [ -z "$site_imaging_forms" ] || printf '%s\n' "$site_imaging_forms"; }

# A card links its workflow's page, never "#".
check "dead placeholder cards" grep -n 'href="#"' index.html

# During the pilot, every Run button opens the system OnDemand (/pun/sys/),
# the README and the landing page say only pilot testers can run workflows,
# and the contribute page, CONTRIBUTING and the proposal form say proposals
# open at launch, and CONTRIBUTING that every workflow author is a pilot
# tester until then. Launch removes every notice at once (CONTRIBUTING.md,
# Status). Buttons still on the dev OnDemand (/pun/dev/) work for no one
# else, so they need every notice.
prelaunch_notice() {
    local dev sys file text kept=() gone=()
    dev=$(git grep -l 'pun/dev/OpenComposer' -- '*.html' ':(exclude)_archive')
    sys=$(git grep -l 'pun/sys/OpenComposer' -- '*.html' ':(exclude)_archive')
    if [ -n "$dev" ] && [ -n "$sys" ]; then
        echo "Run buttons are split: /pun/dev/ in" $dev "and /pun/sys/ in" $sys
        return
    fi
    while IFS='|' read -r file text; do
        if grep -q "$text" "$file"; then
            kept+=("$file (\"$text\")")
        else
            gone+=("$file (\"$text\")")
        fi
    done <<'NOTICES'
README.md|work only for pilot testers until launch
index.html|work only for pilot testers until launch
contribute/index.html|Proposals open at launch
CONTRIBUTING.md|Proposals open at launch
CONTRIBUTING.md|Until launch, every workflow author is a pilot tester
.github/ISSUE_TEMPLATE/proposal.yml|Proposals open at launch
NOTICES
    if [ -n "$dev" ]; then
        for file in "${gone[@]}"; do
            echo "$file: the pre-launch notice is gone, but Run buttons in" $dev "still use /pun/dev/"
        done
    elif [ ${#gone[@]} -gt 0 ]; then
        for file in "${kept[@]}"; do
            echo "$file: launch removed the other pre-launch notices; remove this one too"
        done
    fi
}
check "pre-launch notices match the Run buttons" prelaunch_notice

# A card's status label follows its workflow's row in the CONTRIBUTING tier table,
# whose row titles are the tier names in label[] below.
# tests/bin/test_card_status.sh runs it on fixture trees.
card_status() {
    awk -F'\t' '
        BEGIN {
            label["Run and verified"] = "Active"
            label["Planned"] = "Planned"
            label["Unmaintained"] = "no card"
        }
        FNR == NR {
            if (!($2 in label)) {
                if (!($2 in told)) {
                    names = ""
                    for (k in label) names = names (names == "" ? "" : "; ") k
                    print "CONTRIBUTING.md: tier \"" $2 "\" is not one of: " names
                }
                told[$2] = 1
                next
            }
            want[$1] = label[$2]
            next
        }
        $3 == "-" { print "index.html: " $1 "'"'"'s card has no status label"; next }
        !($1 in want) { print "index.html: " $1 " has no row in the CONTRIBUTING tier table"; next }
        $3 != want[$1] { print "index.html: " $1 " reads " $3 "; its CONTRIBUTING tier says " want[$1] }
    ' <(tiers) <(cards)
}
check "card status matches the CONTRIBUTING tier table" card_status

# The catalogue groups cards by lab: each card sits in a lab section (see
# site_cards), and its page's breadcrumb links that section (../../#<lab>).
# tests/bin/test_lab_sections.sh runs it on fixture trees.
lab_sections() {
    local slug lab page crumbs
    cards | while IFS=$'\t' read -r slug lab _; do
        case "$lab" in
            -) echo "index.html: $slug's card is outside every lab section"; continue ;;
            \?) echo "index.html: $slug's card is in a lab section with no id"; continue ;;
        esac
        page="workflows/$slug/index.html"
        crumbs=""
        [ ! -f "$page" ] || crumbs="$(tr -d '\r' < "$page" | grep 'class="breadcrumb"')"
        grep -qF "href=\"../../#$lab\"" <<< "$crumbs" ||
            echo "$page: the breadcrumb doesn't link its card's lab (../../#$lab)"
    done
}
check "cards sit in a lab section their page's breadcrumb links" lab_sections

# The lab tiles at the top of the catalogue are hand-edited: each lab
# section has exactly one, linking its id, whose "N active · M planned"
# counts its Active and Planned cards, so a new card or a changed status
# can't leave a tile stale, and the tiles run in the lab sections' order.
# The order compares only the sections that have a tile, each by its first
# one, so a missing, stray or second tile fails once, on its own line.
# tests/bin/test_lab_tiles.sh runs it on fixture trees.
lab_tiles() {
    awk -F'\t' '
        FILENAME == ARGV[1] { lab[$1] = 1; order[++n] = $1; next }
        FILENAME == ARGV[2] { if ($3 == "Active") a[$2]++; else if ($3 == "Planned") p[$2]++; next }
        {
            if ($1 == "?") { print "index.html: a lab tile has no href=\"#<lab section id>\""; next }
            if (!($1 in lab)) { print "index.html: a lab tile links #" $1 ", which no lab section has"; next }
            if ($1 in tiled) { print "index.html: an extra lab tile links #" $1; next }
            tiled[$1] = 1; tile_order = tile_order " " $1
            if ($2 == "-") { print "index.html: the " $1 " tile has no \"N active · M planned\" counts"; next }
            if ($2 != a[$1] + 0) print "index.html: the " $1 " tile says " $2 " active; its section has " a[$1] + 0
            if ($3 != p[$1] + 0) print "index.html: the " $1 " tile says " $3 " planned; its section has " p[$1] + 0
        }
        END {
            for (i = 1; i <= n; i++)
                if (!(order[i] in tiled)) print "index.html: lab section " order[i] " has no lab tile"
                else lab_order = lab_order " " order[i]
            if (tile_order != lab_order)
                print "index.html: the lab tiles'\'' order (" substr(tile_order, 2) ") differs from the lab sections'\'' (" substr(lab_order, 2) ")"
        }
    ' <(labs) <(cards) <(tiles)
}
check "lab tiles match their lab sections" lab_tiles

# Run and verified means a real job ran from a clone (#53: two forms sat in
# this tier without one), so a line outside the table cites a job for each
# of them: "`<slug>`", then "(job <ID>" with no backtick between. A renamed
# tier fails card_status.
# tests/bin/test_tier_jobs.sh runs it on fixture trees.
tier_jobs() {
    local doc slug
    doc=$(tr -d '\r' < CONTRIBUTING.md)
    for slug in $(tiers | awk -F'\t' '$2 == "Run and verified" { print $1 }'); do
        grep -qE "\`$slug\`[^\`]*\(job [0-9]+" <<< "$(grep -v '^|' <<< "$doc")" ||
            echo "CONTRIBUTING.md: $slug is Run and verified but no line cites its job: \"\`$slug\` ... (job <ID>\", with no backtick between them"
    done
}
check "Run and verified workflows cite a job" tier_jobs

# An unmaintained workflow sits in the Unmaintained row of the CONTRIBUTING
# tier table, and its page, which stays so its citable versions and cited
# commits still lead somewhere, carries the unmaintained-banner. Demoting
# one takes the Run button off the page, the card off the catalogue, the
# form into _archive/<slug>/, so OpenComposer stops serving it, and its
# manifest with it, since it has no workflow owner left to mention on a
# PR (.github/workflows/owner-mention.yml reads workflows/); this fails
# until every step is done, whichever of the row or the banner came first.
# tests/bin/test_unmaintained.sh runs it on fixture trees.
unmaintained() {
    local page slug rows banners
    rows=$(tiers | awk -F'\t' '$2 == "Unmaintained" { print $1 }')
    banners=$(workflow_pages | xargs -r grep -l 'class="unmaintained-banner"' | xargs -r -n1 dirname | xargs -r -n1 basename)
    for slug in $(sort -u <<< "$rows"$'\n'"$banners"); do
        page="workflows/$slug/index.html"
        if [ ! -f "$page" ]; then
            echo "$page: $slug is Unmaintained, but its page is gone; it stays, with the unmaintained-banner"
            continue
        fi
        grep -qx "$slug" <<< "$rows" ||
            echo "$page: has the unmaintained-banner, but the CONTRIBUTING tier table doesn't list $slug as Unmaintained"
        grep -qx "$slug" <<< "$banners" ||
            echo "$page: $slug is Unmaintained in the CONTRIBUTING tier table, but its page has no unmaintained-banner"
        grep -qE 'class="run-btn|/pun/(dev|sys)/OpenComposer/' "$page" &&
            echo "$page: Unmaintained, but has a Run button"
        grep -qx "$slug" <<< "$(cards | cut -f1)" &&
            echo "index.html: $slug is Unmaintained, but has a catalogue card"
        [ -e "workflows/$slug/form.yml.erb" ] &&
            echo "workflows/$slug/form.yml.erb: $slug is Unmaintained; move its form to _archive/$slug/"
        [ -e "workflows/$slug/manifest.yml" ] &&
            echo "workflows/$slug/manifest.yml: $slug is Unmaintained; move its manifest to _archive/$slug/"
    done
}
check "unmaintained workflows have no Run button, card, live form or manifest" unmaintained

# The guide owns transfer and viewing (CONTRIBUTING.md, Page): its data mover host,
# scratch quota, WinSCP note, Globus link (app.globus.org) and Katana scratch
# collection ID stay out of workflow pages, so a change of collection edits the
# guide and the ID in this pattern, and no workflow page.
guide_copies() {
    workflow_pages | xargs -r grep -H -n -i 'kdm\.restech\|128 GB\|winscp\|app\.globus\.org\|ee4d18e3-a68d-447a-8acc-8b97771239d4'
}
check "workflow page repeats the guide (link guide/#stage or #view)" guide_copies

# A workflow page is written from templates/workflow-page.html
# (CONTRIBUTING.md, Page), whose placeholders are {{NAME}}, filled by
# bin/new-workflow, and {{TODO: ...}}, written by the author. Every
# workflow page fails with a placeholder left ("{{" anywhere), or with a
# script (a <script>, an on...= attribute in a tag, a javascript: link),
# an <iframe>, <object> or <embed>. Every one but hello-world, which keeps
# its own styles, fails with styles from outside IRIS: a <style> element, a
# style= attribute, or a <link> whose href the template's <link>s don't
# have. A page with a form, hello-world apart, keeps the template's fixed
# sections, each id="..." the template has, and its wf-review line, word
# for word. tests/bin/test_page_template.sh runs it on fixture trees.
page_template() {
    local tpl=templates/workflow-page.html f d styles sections
    [ -f "$tpl" ] || { echo "$tpl is missing"; return; }
    for f in $(workflow_pages); do
        d=$(dirname "$f")
        styles=1; sections=1
        [ "$d" = workflows/hello-world ] && { styles=0; sections=0; }
        [ -f "$d/form.yml.erb" ] || sections=0
        awk -v f="$f" -v tpl="$tpl" -v styles="$styles" -v sections="$sections" '
            function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
            # The href of each <link> tag in s, as keys of out.
            function links(s, out,   t) {
                while (match(s, /<[Ll][Ii][Nn][Kk][ \t][^>]*>/)) {
                    t = substr(s, RSTART, RLENGTH); s = substr(s, RSTART + RLENGTH)
                    out[match(t, /href="[^"]*"/) ? substr(t, RSTART + 6, RLENGTH - 7) : "(no href)"] = 1
                }
            }
            # The value of each id="..." in s, as keys of out.
            function ids(s, out) {
                while (match(s, / id="[^"]*"/)) { out[substr(s, RSTART + 5, RLENGTH - 6)] = 1; s = substr(s, RSTART + RLENGTH) }
            }
            { sub(/\r$/, "") }
            FNR == NR {
                links($0, ok); ids($0, need)
                if (review == "" && /class="wf-review"/) review = trim($0)
                next
            }
            {
                lc = tolower($0)
                if (index($0, "{{")) print f ":" FNR ": a placeholder left to fill ({{...}})"
                if (lc ~ /<(script|iframe|object|embed)[ \t>\/]|<script$/ || lc ~ /<[a-z][^>]*[ \t]on[a-z]+[ \t]*=/ || lc ~ /javascript:/)
                    print f ":" FNR ": a script, iframe or embed; IRIS pages carry none"
                if (styles && (lc ~ /<style[ \t>]/ || lc ~ /<[a-z][^>]*[ \t]style[ \t]*=/))
                    print f ":" FNR ": a style of its own; pages use IRIS'"'"'s styles, assets/iris.css"
                if (styles) {
                    split("", got); links($0, got)
                    for (h in got) if (!(h in ok)) print f ":" FNR ": a <link> to " h ", which " tpl " does not have"
                }
                ids($0, have)
                if (review != "" && trim($0) == review) has_review = 1
            }
            END {
                if (!sections) exit
                for (i in need) if (!(i in have)) print f ": no id=\"" i "\" section, which " tpl " has"
                if (!has_review) print f ": no wf-review line as " tpl " words it"
            }' "$tpl" "$f"
    done
}
check "page template rules (templates/workflow-page.html)" page_template

# bin/new-workflow leaves {{TODO: ...}} placeholders on a new workflow's
# card and in its manifest, as on its page, for its author to write, and
# the tier table's line citing its job (tier_jobs). Any "{{" fails here.
# tests/bin/test_new_workflow.sh runs it on a scaffold.
placeholders() {
    local f
    for f in index.html workflows/*/manifest.yml; do
        [ -f "$f" ] && tr -d '\r' < "$f" | grep -n '{{' | sed "s|^\([0-9]*\):.*|$f:\1: a placeholder left to fill ({{...}})|"
    done
}
check "placeholders left in index.html or a manifest" placeholders

# Every catalogue workflow with a form names its workflow owner in its
# manifest (bin/manifest-owner gives the shape) and on its page, under the
# description, as <p class="wf-owner"> linking their GitHub profile and
# then their email as a mailto: link reading the same address (the
# owner line in templates/workflow-page.html), with the same login, name
# and email in both. .github/workflows/owner-mention.yml
# mentions the manifest's owner on a PR that touches the folder, which
# reaches them without write access, as CODEOWNERS can't (#136), so no
# CODEOWNERS file GitHub reads holds a /workflows/ line. hello-world is
# onboarding, and Planned workflows have no form.
# tests/bin/test_workflow_owner.sh runs it on fixture trees.
# shellcheck disable=SC2154 # check_home is bin/check's: the clone whose tools rules call
workflow_owner() {
    local f d page login name mailto email_text m_login m_name m_email
    for f in .github/CODEOWNERS CODEOWNERS docs/CODEOWNERS; do
        tr -d '\r' 2>/dev/null < "$f" | grep -nE '^[^#]*workflows/' | sed "s|^|$f:|;s|\$| (a workflow's owner goes in its manifest.yml, not CODEOWNERS)|"
    done
    for f in workflows/*/form.yml.erb; do
        d=$(dirname "$f")
        [ "$d" = workflows/hello-world ] && continue
        page=$(tr -d '\r' 2>/dev/null < "$d/index.html" |
            sed -nE 's|.*<p class="wf-owner">Workflow owner: <a href="https://github\.com/([A-Za-z0-9-]+)"[^>]*>([^<]*)</a>(.*)|\1\t\2\t\3|p' | sed -n 1p)
        IFS=$'\t' read -r login name page <<< "$page"
        mailto=$(sed -nE 's|^ · <a href="mailto:([^"]*)">([^<]*)</a></p>.*|\1|p' <<< "$page")
        email_text=$(sed -nE 's|^ · <a href="mailto:([^"]*)">([^<]*)</a></p>.*|\2|p' <<< "$page")
        [ -n "$login" ] ||
            echo "$d/index.html: no workflow owner (templates/workflow-page.html's <p class=\"wf-owner\"> line)"
        [ -z "$login" ] || [ -n "$mailto" ] ||
            echo "$d/index.html: the workflow owner line has no contact (· <a href=\"mailto:<email>\"><email></a> after the name, as templates/workflow-page.html has it)"
        [ -z "$mailto" ] || [ "$mailto" = "$email_text" ] ||
            echo "$d/index.html: the owner's contact links mailto:$mailto but reads \"$email_text\""
        "$check_home/bin/manifest-owner" "$d/manifest.yml" 2>&1 || continue
        m_login=$("$check_home/bin/manifest-owner" "$d/manifest.yml" github)
        m_name=$("$check_home/bin/manifest-owner" "$d/manifest.yml" name)
        m_email=$("$check_home/bin/manifest-owner" "$d/manifest.yml" email)
        [ -n "$login" ] || continue
        [ "$login" = "$m_login" ] ||
            echo "$d: the page's workflow owner is $login, the manifest's is $m_login"
        [ "$name" = "$m_name" ] ||
            echo "$d: the page names the workflow owner \"$name\", the manifest \"$m_name\""
        [ -z "$mailto" ] || [ "$mailto" = "$m_email" ] ||
            echo "$d: the page's owner contact is $mailto, the manifest's email is $m_email"
    done
}
check "workflow owner in the manifest and on the page" workflow_owner

# A workflow page lists its citable versions by DOI, date and commit, never
# as a version number (ADR-0002): one line each in its "Cite this workflow"
# block (id="cite"), a WorkflowHub workflow DOI with a YYYY-MM-DD date and
# a <code> commit. Any other DOI on the page fails, so Katana's stays in the
# README. "No citable version yet" goes when the first DOI is pasted in.
# tests/bin/test_citable_versions.sh runs it on fixture trees.
citable_versions() {
    local f
    for f in $(workflow_pages); do
        tr -d '\r' < "$f" | awk -v f="$f" '
            / id="cite"/ { cite = 1 }
            cite && /<\/details>/ { cite = 0 }
            cite && /(^|[^A-Za-z0-9])v[0-9]+([^A-Za-z0-9]|$)|[Vv]ersion [0-9]/ {
                print f ":" NR ": a version label; list it by DOI, date and commit only" }
            cite && /No citable version yet/ { none_line = NR }
            /10\.[0-9][0-9][0-9][0-9]+\// {
                has_doi = 1
                line = $0
                while (match(line, /10\.[0-9][0-9][0-9][0-9]+\/[^ "<>]+/)) {
                    doi = substr(line, RSTART, RLENGTH); line = substr(line, RSTART + RLENGTH)
                    if (doi !~ /^10\.48546\/workflowhub\.workflow\.[0-9]+\.[0-9]+$/)
                        print f ":" NR ": " doi " is not a WorkflowHub workflow DOI (10.48546/workflowhub.workflow.<id>.<n>)"
                }
                if ($0 !~ /[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]/) print f ":" NR ": a DOI with no YYYY-MM-DD date"
                if ($0 !~ /<code>[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]+<\/code>/) print f ":" NR ": a DOI with no <code> commit"
            }
            END { if (none_line && has_doi) print f ":" none_line ": \"No citable version yet\" beside a listed DOI" }'
    done
}
check "citable versions on workflow pages" citable_versions

# CITATION.cff's identifiers list every citable version's DOI, and only
# those: the same set as the workflow pages (CONTRIBUTING.md, Registering
# on WorkflowHub, step 6). Only the identifiers block counts, without
# its comments: a # at the start of a line or after whitespace, so a URL's
# #fragment stays. tests/bin/test_citation_cff.sh runs it on fixture trees.
citation_cff() {
    local re='10\.48546/workflowhub\.workflow\.[0-9]+\.[0-9]+' pages cff
    pages=$(workflow_pages | xargs -r grep -ohE "$re" | sort -u)
    cff=$(tr -d '\r' < CITATION.cff | awk '/^[^ \t#]/ { ids = /^identifiers:/ } ids { sub(/(^|[ \t])#.*/, ""); print }' |
        grep -oE "$re" | sort -u)
    comm -23 <(echo "$pages") <(echo "$cff") | grep . | sed 's/$/ is on a workflow page; add it to identifiers in CITATION.cff/'
    comm -13 <(echo "$pages") <(echo "$cff") | grep . | sed 's/$/ is in CITATION.cff but on no workflow page/'
}
check "CITATION.cff and workflow pages list the same citable versions" citation_cff

# A rename reaches every copy of the name: each page's top-bar logo reads
# the same (and has one), and the citation example in README's quoted
# lines gives CITATION.cff's title, which must be a double-quoted title:.
# The logo is read with line breaks removed, so it may wrap.
# tests/bin/test_site_name.sh runs it on fixture trees.
site_name() {
    local f logo logos="" title
    for f in $(pages); do
        logo=$(tr -d '\r\n' < "$f" | grep -o 'nav-logo-text">[^<]*' | sed -n 1p |
            sed 's/^nav-logo-text">//; s/^[[:space:]]*//; s/[[:space:]]*$//')
        if [ -z "$logo" ]; then echo "$f has no nav-logo-text logo"; else logos+="$f: $logo"$'\n'; fi
    done
    if [ "$(sed 's/^[^:]*: //' <<< "$logos" | grep . | sort -u | wc -l)" -gt 1 ]; then
        echo "the pages' logos differ; make them read the same:"
        printf '%s' "$logos"
    fi
    [ -f CITATION.cff ] && [ -f README.md ] || return 0
    title=$(tr -d '\r' < CITATION.cff | sed -n 's/^title: *"\(.*\)" *$/\1/p')
    if [ -z "$title" ]; then
        echo "CITATION.cff has no double-quoted title: line"
    elif ! grep -qF -- "*$title*" <<< "$(tr -d '\r' < README.md | grep -E '^[[:space:]]*>')"; then
        echo "README.md's citation example (a > quoted line) doesn't give CITATION.cff's title, *$title*"
    fi
}
check "page logos match; README cites CITATION.cff's title" site_name
