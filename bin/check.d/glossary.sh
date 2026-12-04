# shellcheck shell=bash
# shellcheck disable=SC2154 # check_home is set by bin/check
# bin/check's glossary rules: page text, GLOSSARY.md's own entries, names
# and a change's new Avoid words keep to GLOSSARY.md's terms. Sourced by
# bin/check, whose header says how a concern file registers its rules and
# calls a tool.

# Page text keeps to GLOSSARY.md's terms (CODING_STANDARDS.md). Only the
# Avoid words that have drifted onto pages are matched, since most Avoid
# words (sync, results, app) are fine in other senses: "scan" for Volume,
# "upload" and "staging" for Transfer (#90, #215), and "Files app" for
# Files. "stage" is not matched, since a diagram's "stages" is ordinary
# English and the guide keeps its #stage id for old links.
# tests/bin/test_avoid_words.sh runs it on fixture trees.
check "page uses a glossary Avoid word (see GLOSSARY.md)" \
    git grep -niE '\bscans?\b|\bupload|\bstaging\b|files app' -- '*.html' ':(exclude)_archive'

# A GLOSSARY.md entry's definition uses none of its own Avoid words, as a
# whole word in any case: Minting was first defined as "Publishing a
# citable version", with publishing on its Avoid list (#213's review).
# A definition that names one on purpose is listed here as <term>:<word>,
# with why, and a listed pair its entry no longer uses fails too, so the
# list can't go stale. tests/bin/test_glossary_avoid.sh runs it on fixture
# trees.
glossary_avoid_kept=(
    "Workflow:job"           # "the code the job runs": a run's PBS job, not the workflow
    "Environment:venv"       # imaging/1, from before containers, really is a venv
    "Container:Image"        # says registries call it an image and IRIS never does
    "Endpoint:Collection"    # quotes Globus's own word, then keeps endpoint
    # The definition's genus, the shape Minting's was: kept until the IRIS
    # maintainer rewords them (#213's retro).
    "Proposal:Request"       # "A workflow author's request"
    "Lab:Group"              # "The imaging facility or research group"
    "Lab:facility"
)
glossary_avoid() {
    [ -f GLOSSARY.md ] || return 0
    KEPT_="$(printf '%s\n' "${glossary_avoid_kept[@]}")" awk '
        BEGIN { n = split(tolower(ENVIRON["KEPT_"]), k, "\n"); for (i = 1; i <= n; i++) kept[k[i]] = 1 }
        # has_word <text> <word>: <word> stands in <text> as a whole word,
        # matched as a literal string, so an Avoid word needs no escaping.
        function has_word(s, w,   at, before, after) {
            while ((at = index(s, w)) > 0) {
                before = at > 1 ? substr(s, at - 1, 1) : ""
                after = substr(s, at + length(w), 1)
                if (before !~ /[a-z]/ && after !~ /[a-z]/) return 1
                s = substr(s, at + 1)
            }
            return 0
        }
        function flush(   n, i, w, pair, j) {
            n = split(avoid, words, /, */)
            for (i = 1; i <= n; i++) {
                w = tolower(words[i]); gsub(/^ +| +$/, "", w)
                if (w == "") continue
                pair = tolower(term) ":" w
                for (j = 1; j <= ndef; j++) {
                    if (!has_word(tolower(def[j]), w)) continue
                    if (pair in kept) used[pair] = 1
                    else printf "GLOSSARY.md:%d: %s'"'"'s definition uses its own Avoid word \"%s\"\n", line[j], term, words[i]
                }
            }
        }
        { sub(/\r$/, "") }
        /^\*\*[^*]+\*\*:/ { term = $0; sub(/^\*\*/, "", term); sub(/\*\*:.*/, "", term); ndef = 0; next }
        /^_Avoid_:/ { if (term != "") { seen[tolower(term)] = 1; avoid = $0; sub(/^_Avoid_: */, "", avoid); flush() }; term = ""; next }
        term != "" && NF { def[++ndef] = $0; line[ndef] = NR }
        END {
            for (p in kept)
                if (p != "" && !(p in used) && (substr(p, 1, index(p, ":") - 1) in seen))
                    print "bin/check: glossary_avoid_kept lists " p ", which its GLOSSARY.md entry no longer uses; drop it"
        }
    ' GLOSSARY.md
}
check "glossary entry uses its own Avoid word" glossary_avoid

# Code keeps to GLOSSARY.md's terms too. Only the Avoid words no code
# needs in another sense are matched, the ones .githooks/avoid-names lists,
# as a word or a name's part, across a line break and a comment marker
# too, as "system OpenComposer" sat in lib/katana.sh after #163.
# .githooks/commit-msg refuses them in a commit message with the same
# list. The glossary and the ADRs name them on purpose, as this rule, the
# list and their tests do. A workflow's library copy, workflows/<slug>/lib/,
# keeps lib/'s words at the commit bin/libcopy recorded, so lib/ answers
# for it.
avoid_names() {
    local not=(':(exclude)_archive' ':(exclude)GLOSSARY.md' ':(exclude)docs/adr'
        ':(exclude)bin/check.d/glossary.sh' ':(exclude).githooks/avoid-names' ':(exclude)tests/bin/test_avoid_names.sh' ':(exclude)tests/bin/test_untracked.sh'
        ':(exclude)workflows/*/lib/*')
    git ls-files -z -- "${not[@]}" | xargs -0 -r perl "$check_home/.githooks/avoid-names.pl"
}
check "name uses a glossary Avoid word (see GLOSSARY.md)" avoid_names

# A word a change adds to an _Avoid_ list leaves no uses behind
# (CODING_STANDARDS.md): bin/avoid-uses --new lists each use in tracked
# files of a word GLOSSARY.md's _Avoid_ lists gained since the merge-base
# with origin/main, so it fails a branch, never main itself, and the full
# run before a push sees the branch. #231's glossary commit made "batch"
# Image set's Avoid word while Review batch and the forms' Batch size
# still used it, which only review caught. A use kept on purpose, since
# it means something else, is listed here as <word>:<path>, with why, as
# glossary_avoid_kept lists its pairs. A pair fails once its word is on
# no _Avoid_ list or its file no longer holds the word, so the list can't
# go stale after the word stops being new. tests/bin/test_avoid_uses.sh
# runs it on fixture trees.
new_avoid_kept=()
new_avoid_uses() {
    git rev-parse -q --verify origin/main > /dev/null || return 0
    local out pair word path words
    out="$(python3 "$check_home/bin/avoid-uses" --new 2>&1)"
    [ ${#new_avoid_kept[@]} = 0 ] || words="$(python3 "$check_home/bin/avoid-uses" --words)"
    for pair in "${new_avoid_kept[@]}"; do
        word="${pair%%:*}" path="${pair#*:}"
        # Drops the pair's own lines: <path>:<line>: "<word>", ...
        out="$(W_="$word" P_="$path" awk '
            !(index($0, ENVIRON["P_"] ":") == 1 && index(tolower($0), ": \"" tolower(ENVIRON["W_"]) "\", "))' <<< "$out")"
        if ! grep -qixF -- "$word" <<< "$words"; then
            echo "bin/check: new_avoid_kept lists $pair, but no GLOSSARY.md _Avoid_ list names \"$word\"; drop it"
        elif ! grep -qiwF -- "$word" "$path" 2> /dev/null; then
            echo "bin/check: new_avoid_kept lists $pair, but $path no longer uses \"$word\"; drop it"
        fi
    done
    [ -z "$out" ] || printf '%s\n' "$out"
}
check "new glossary Avoid word still used (see GLOSSARY.md)" new_avoid_uses
