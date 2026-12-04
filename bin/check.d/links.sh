# shellcheck shell=bash
# shellcheck disable=SC2154 # check_home is set by bin/check
# bin/check's link and URL rules, sourced by bin/check, whose header says
# how a concern file registers its rules and calls a tool.

# The site is served from the /iris/ subpath, so every link is relative
# (../../ from a workflow page).
check "root-absolute links" grep -rn 'href="/' . --include=*.html

check "pre-transfer repo URL" grep -rn 'github\.com/PatrickTung/iris\|https://patricktung\.github\.io/iris' . --exclude-dir=.git --exclude-dir=_archive --exclude=AGENTS.md --exclude=check
# patricktung-unsw is also a workflow author's account, so a digest map
# line, in lib/katana.sh or a workflow's library copy of it, naming its
# own container, whole, which an author's pull request pins until the
# review batch copies it, passes (#201); pre-push refuses one in
# lib/katana.sh on main, and #256 has it refuse one in a copy too. The
# lines passed are exactly those bin/digest-map entries --authors lists,
# by file and line (#282); while the tool refuses a line, it lists none.
# Any other mention fails, except in AGENTS.md, this file and the rule's
# own test, which name the account to describe it, and under .claude/,
# gitignored, whose harness worktrees hold old checkouts of this rule.
stale_account() {
    local authors
    authors=$("$check_home/bin/digest-map" entries --authors 2>/dev/null | cut -f1,2 | sed 's|^|./|; s|\t|:|; s|$|:|')
    grep -rn 'patricktung-unsw\|ares-pages' . --exclude-dir=.git --exclude-dir=.claude --exclude=AGENTS.md --exclude=links.sh --exclude=test_stale_account.sh |
        awk 'NR == FNR { if ($0 != "") exempt[$0] = 1; next }
            { split($0, f, ":"); if (!((f[1] ":" f[2] ":") in exempt)) print }' <(printf '%s\n' "$authors") - || true
}
check "stale account or old repo" stale_account
check "wrong WorkflowHub project; ours is 472" grep -rn 'workflowhub.eu/projects/24' . --include=*.html

# A Markdown file's lines outside its fenced code blocks (``` or ~~~,
# indented or not), where GitHub renders no heading and no link.
md_prose() {
    tr -d '\r' < "$1" | awk '/^ *(```|~~~)/ { fence = !fence; next } !fence'
}

# The anchors GitHub gives a Markdown file's headings, one per line: the
# heading's text, with a link in it reduced to its words, lowercased, every
# ASCII character but letters, digits, spaces, - and _ dropped, spaces
# made -, and -1, -2 ... added to repeats. Non-ASCII is dropped too, which
# matches GitHub for dashes but not for letters such as é: keep headings
# that a link targets in ASCII letters.
md_anchors() {
    md_prose "$1" | awk '
        !/^##?#?#?#?#? / { next }
        {
            h = $0; sub(/^#+ +/, "", h); sub(/ +#+ *$/, "", h)
            gsub(/\]\([^)]*\)/, "", h)
            h = tolower(h); gsub(/[^a-z0-9 _-]/, "", h); gsub(/ /, "-", h)
            a = h; if (seen[h]++) a = h "-" (seen[h] - 1)
            print a
        }'
}

# Print $2 (a link in $1, relative to $3) if it reaches no file, or if its
# #fragment names no id there: an id="..." in a page, a heading's anchor
# in a Markdown file.
resolve_link() {
    local from="$1" link="$2" base="$3" path frag target
    path="${link%%#*}"
    frag=""; [[ "$link" == *"#"* ]] && frag="${link#*#}"
    if [ -z "$path" ]; then target="$from"
    elif [ -d "$base/$path" ] && [[ "$from" == *.md ]] && [ -z "$frag" ]; then return  # GitHub lists the folder
    elif [ -d "$base/$path" ]; then target="$base/$path/index.html"
    else target="$base/$path"
    fi
    if [ ! -f "$target" ]; then echo "$from: $link: no such file"
    elif [ -z "$frag" ]; then :
    elif [[ "$target" == *.md ]]; then
        grep -qxF -- "$frag" <<< "$(md_anchors "$target")" || echo "$from: $link: no heading with that anchor"
    elif ! grep -qF " id=\"$frag\"" "$target"; then echo "$from: $link: no id=\"$frag\""
    fi
}

# resolve_link each link read from stdin, found in $1, relative to $2.
resolve_each() {
    local link
    tr -d '\r' | sort -u | while IFS= read -r link; do resolve_link "$1" "$link" "$2"; done
}

# Every local link resolves, anchor included: relative hrefs and srcs (a
# screenshot's <img>) in the site's pages, the relative links and #anchors
# in every tracked Markdown file, and docs.restech.unsw.edu.au/iris/ URLs in any tracked file outside the
# desktop tools and their tests.
local_links() {
    local f url
    for f in $(pages); do
        grep -oE '(href|src)="[^"]*"' "$f" | sed -E 's/^(href|src)="//; s/"$//' | grep -vE '^(https?|mailto):' |
            resolve_each "$f" "$(dirname "$f")"
    done
    git ls-files '*.md' ':(exclude)_archive' | while IFS= read -r f; do
        md_prose "$f" | sed 's/`[^`]*`//g' | grep -oE '\]\([^)]+\)' |
            sed 's/^](//; s/)$//' | grep -vE '^(https?|mailto):' | resolve_each "$f" "$(dirname "$f")"
    done
    git grep -lE 'docs\.restech\.unsw\.edu\.au/iris/' -- ':(exclude)_archive' ':(exclude)bin' ':(exclude)tests' | while IFS= read -r f; do
        tr -d '\r' < "$f" | grep -oE 'https://docs\.restech\.unsw\.edu\.au/iris/[^]) "<>`]*' |
            while IFS= read -r url; do echo "./${url#https://docs.restech.unsw.edu.au/iris/}"; done |
            resolve_each "$f" .
    done
}
check "broken local links" local_links

# The README's repo map names paths a researcher can open; <workflow>
# stands for any workflow folder.
readme_paths() {
    local p first
    tr -d '\r' < README.md | grep '^| `' | cut -d'|' -f2 | grep -oE '`[^`]+`' | tr -d '`' |
        while IFS= read -r p; do
            first=$(compgen -G "${p//<workflow>/*}" | sed -n 1p)
            [ -n "$first" ] && [ -e "$first" ] || echo "README.md: $p does not exist"
        done
}
check "README repo map names real paths" readme_paths

# Researchers reach iris-view and iris-compare with `module load iris`
# (ADR-0003), so no page, form or README gives a full path to either: a
# "/iris-view" or "/iris-compare" in its text fails, as does a path join
# ending in "iris-..." (File.join(bin, "iris-view")) in a form's <%= %>
# output. A form's Ruby code blocks (<% %>, <%- -%>) are skipped, since
# that is where the dev-clone branch builds its full paths. iris-rebuild
# isn't in the module, so its full path stays; maintainer text
# (CONTRIBUTING, bin/) and _archive/ aren't read. Pages are read from
# git's index, as local_links does, so a copy such as a worktree inside
# the clone isn't. tests/bin/test_module_paths.sh runs it on fixture trees.
module_paths() {
    local re='/iris-(view|compare)([^A-Za-z0-9_-]|$)' f
    git grep -nE "$re" -- '*.html' ':(exclude)_archive'
    [ ! -f README.md ] || grep -nE "$re" README.md | sed 's|^|README.md:|'
    for f in workflows/*/form.yml.erb; do
        [ -f "$f" ] || continue
        tr -d '\r' < "$f" | awk -v f="$f" -v re="$re" '
            {
                line = $0; out = ""
                while (line != "") {
                    if (code) {
                        i = index(line, "%>"); if (!i) break
                        line = substr(line, i + 2); code = 0; continue
                    }
                    i = index(line, "<%"); if (!i) { out = out line; break }
                    out = out substr(line, 1, i - 1); line = substr(line, i + 2)
                    if (substr(line, 1, 1) == "=") out = out "<%"; else code = 1
                }
                if (out ~ re || out ~ /, *"iris-(view|compare)"/) print f ":" NR ": " $0
            }'
    done
}
check "full paths to iris-view or iris-compare (give module load iris, then the command)" module_paths

# IRIS questions go to the IRIS maintainer, not a shared inbox (IRIS
# maintainer, 2026-10-22). Only what needs a Katana administrator, such as
# accounts, goes to restech.support@unsw.edu.au.
check "IRIS contact is patrick.tung@unsw.edu.au" git grep -niE '(restech|imaging)@unsw\.edu\.au' -- ':(exclude)_archive'
