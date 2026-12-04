# shellcheck shell=bash
# shellcheck disable=SC2154 # check_home is set by bin/check
# bin/check's lint rules: how the repo's scripts are written and stored.
# Sourced by bin/check, which says how a concern file registers its rules.

# Non-ASCII breaks PowerShell 5.1. Checked with perl, not grep: grep -P
# exits 2 in Git Bash, which reads as clean; [^ -~] flags every line of a
# CRLF working copy (core.autocrlf is on); and WSL's grep missed a real
# non-ASCII byte with both [^[:print:][:space:]] and a \x80-\xff range.
# tests/bin/test_non_ascii_ps1.sh runs it on fixture trees.
non_ascii_ps1() {
    find . -name '*.ps1' -not -path './.git/*' -print0 |
        xargs -0 -r perl -ne 'if (/[^\x00-\x7f]/) { print "$ARGV\n"; close ARGV }'
}
check "non-ASCII in PowerShell scripts" non_ascii_ps1

# Scripts run by path need the executable bit in git: bin/exec-bits says
# why and holds the list, and .githooks/pre-commit refuses a commit it
# prints for.
# tests/bin/test_exec_bits.sh runs both on a fixture repo.
check "exec bits: scripts run by path are 100755 (git update-index --chmod=+x, after git add -N for an untracked one)" "$check_home/bin/exec-bits"

# gh takes the current directory's repo unless told, so from the fork's
# clone it reaches unsw-restech/OpenComposer (#179's retro, #207). Every
# repo-scoped gh call in bin/, lib/ and .githooks/, shell or Python, names
# a repo with -R or --repo on the call's first line, where IRIS's comes
# from bin/github-repo.sh; any -R on that line counts. gh api takes no -R,
# so its path names the repo rather than gh's {owner}, {repo} or {branch}
# placeholders. Comment lines, notes (*.md) and this file, which names the
# calls, aside. tests/bin/test_gh_repo.sh runs it on fixture trees.
gh_repo() {
    local sub='(pr|issue|run|workflow|secret|variable|release|label|cache|ruleset|api)'
    local sh='(^|[^[:alnum:]_./-])gh +' py="[\"']gh[\"'], *[\"']"
    git grep -nIE -e "$sh$sub( |\$)" -e "$py${sub}[\"']" \
        -- bin lib .githooks ':(exclude)*.md' ':(exclude)bin/check.d/lint.sh' |
        tr -d '\r' |
        awk -v sh="$sh" -v py="$py" '{
            i = index($0, ":"); at = substr($0, 1, i - 1); rest = substr($0, i + 1)
            i = index(rest, ":"); n = substr(rest, 1, i - 1); line = substr(rest, i + 1)
            if (line ~ /^[ \t]*#/) next
            if (line ~ (sh "api( |$)") || line ~ (py "api")) {
                if (line ~ /\{(owner|repo|branch)\}/)
                    print at ":" n ": gh api path uses a {placeholder}, filled from the current directory'"'"'s repo; name the repo"
            } else if (line !~ /(^|[ "\047])(-R|--repo)([ "\047=]|$)/)
                print at ":" n ": gh call without -R or --repo (IRIS'"'"'s repo is in bin/github-repo.sh)"
        }'
}
check "gh calls name their repo" gh_repo

# A pipe into a reader that exits before its input ends, grep -q (alone or
# among combined short options), grep --quiet or head, leaves a writer
# still holding output facing a closed pipe: with SIGPIPE ignored it prints
# "Broken pipe", which fails any check that reads output as failure (#239's
# CI run), and under pipefail the pipeline returns 141 on a match (#242).
# Every shell file shellcheck reads is checked but the workflows' library
# copies, which library_copies holds equal to lib/. A pipe whose | ends the
# line counts, as does one inside a quoted command, such as one sent over
# ssh; a here-string (grep -q x <<< "$(cmd)") or a file argument is no pipe.
# Whole-line comments aren't read. shell_files is bin/check's.
# tests/bin/test_early_exit_pipes.sh runs it on fixture trees.
early_exit_pipes() {
    local files
    mapfile -t files < <(git ls-files | grep -v '^workflows/[^/]*/lib/' | shell_files)
    [ ${#files[@]} -gt 0 ] || return 0
    awk '
        # early(<text after a |>): whether the command it starts is head, or
        # grep with -q among its options before its pattern.
        function early(rest,   n, w, k, j, o, c) {
            n = split(rest, w, /[[:space:];)]+/)
            k = 1
            while (k <= n && w[k] == "") k++
            # |& pipes standard error too.
            if (w[k] == "&") k++
            else if (w[k] ~ /^&/) w[k] = substr(w[k], 2)
            # Assignments before a command, such as LC_ALL=C.
            while (k <= n && w[k] ~ /^[A-Za-z_][A-Za-z0-9_]*=/) k++
            if (w[k] == "command") k++
            if (w[k] == "head") return 1
            if (w[k] != "grep" && w[k] != "egrep" && w[k] != "fgrep") return 0
            for (k++; k <= n; k++) {
                o = w[k]
                if (o == "--quiet" || o == "--silent") return 1
                if (o == "--" || o !~ /^-/) return 0
                if (o ~ /^--/) continue
                for (j = 2; j <= length(o); j++) {
                    c = substr(o, j, 1)
                    if (c == "q") return 1
                    # An option taking an argument ends the cluster; on its
                    # own, its argument is the next word.
                    if (index("efmABCdD", c)) { if (j == length(o)) k++; break }
                }
            }
            return 0
        }
        FNR == 1 { pending = 0 }
        {
            line = $0
            sub(/\r$/, "", line)
            if (line ~ /^[[:space:]]*#/) next
            s = (pending ? "|" : "") line
            for (i = 1; i <= length(s); i++) {
                if (substr(s, i, 1) != "|") continue
                if (substr(s, i + 1, 1) == "|") { i++; continue }
                if (early(substr(s, i + 1))) {
                    print FILENAME ":" FNR ": a pipe into grep -q or head, which stops reading before its writer is done; use a reader that takes all its input (sed -n 1p for head, a here-string or the file as an argument for grep -q)"
                    break
                }
            }
            t = line
            sub(/[[:space:]]*\\?[[:space:]]*$/, "", t)
            pending = (t ~ /(^|[^|])\|$/)
        }' "${files[@]}"
}
check "early-exit pipes" early_exit_pipes
