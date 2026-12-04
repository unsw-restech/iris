# shellcheck shell=bash
# bin/check's commit and git rules, sourced by bin/check, which runs them
# with the tree being checked as the current folder: what git's index
# misses, the hooks a checkout runs, and what commit messages carry.

# Most checks read git's index (git grep, git ls-files), so they skip a
# file not yet added, and a run before committing passes on it: #167's new
# test named Katana's Python module and failed only once committed (#159).
# git add -N <file> adds it with nothing staged, and every check sees it.
# plan.md is never committed, so .gitignore keeps it out.
check "untracked file the checks can't see (git add -N it)" git ls-files --others --exclude-standard

# Each checkout runs its own hooks, which call its own tools. An absolute
# core.hooksPath sends every worktree to one clone's hooks, which still
# call the worktree's tools: spec #276's push to main from its worktree met
# the main clone's old pre-push calling the branch's new bin/digest-map,
# which had dropped the command it called. Unset, as in CI, passes.
hooks_path() {
    local p
    p="$(git config --get core.hooksPath)" || return 0
    [ "$p" = .githooks ] || echo "core.hooksPath is $p, so a worktree runs another checkout's hooks; run: git config core.hooksPath .githooks"
}
check "core.hooksPath is .githooks" hooks_path

# Commit messages carry no AI attribution from any tool: a Co-authored-by
# trailer makes an AI tool's account a GitHub contributor, and removing one
# means rewriting history, so every such trailer fails, human ones included.
# Also fails on *-Session: trailers and "Generated with" lines, by the
# patterns in .githooks/attribution-patterns, which .githooks/commit-msg
# applies before a commit exists. Checked over all of main's history,
# which has been rewritten clean (the old histories are in a private
# backup). Needs a full clone, so CI checks out full history. Reads the
# repo of the tree checked, so bin/check --tree checks a scratch repo's
# history, as tests/bin/test_attribution.sh does.
ai_attribution() {
    local pattern args=()
    # shellcheck disable=SC2154 # check_home is bin/check's, which sources this file
    while IFS= read -r pattern; do args+=(--grep="$pattern"); done < "$check_home/.githooks/attribution-patterns"
    git log --oneline -i -E "${args[@]}" HEAD
}
check "AI attribution in commit messages" ai_attribution

# A conflicted merge finished with `git commit --no-edit` keeps git's
# commented "# Conflicts:" list in its message; finish one with
# `git commit -m "<message>"` instead. .githooks/commit-msg refuses one
# before it exists. Reads the tree's repo, as above.
conflict_lists() {
    git log --oneline -E --grep='^# Conflicts:' HEAD
}
check "git's conflict list in commit messages" conflict_lists
