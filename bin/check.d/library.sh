# shellcheck shell=bash
# check_home is bin/check's, which sources this file.
# shellcheck disable=SC2154
# bin/check's library rules: the library's test jobs, what lib/ imports,
# the workflows' copies of its job side, their run proofs, the run
# directory's file names and the module's commands. Sourced by bin/check,
# whose header says how a concern file registers its rules and calls a
# tool.

# The library's Katana test jobs test no one workflow, so they carry a tag
# of their own and stay out of any workflow's run count.
# tests/bin/test_library_job_tags.sh runs it on fixture trees.
library_job_tags() {
    local f
    for f in lib/tests/katana/*.pbs; do
        [ -f "$f" ] || continue
        grep -qx '#PBS -A iris-tests' <<< "$(tr -d '\r' < "$f")" || echo "$f: no '#PBS -A iris-tests'"
    done
}
check "library test jobs use the iris-tests usage tag" library_job_tags

# The library depends on no workflow, so copying a workflow's folder leaves
# its tests whole: nothing under lib/ imports a module from a workflow's
# src/ or tests/. tests/bin/test_library_imports.sh runs it on fixture trees.
library_imports() {
    local modules
    modules="$(git ls-files 'workflows/*/src/*.py' 'workflows/*/tests/*.py' | xargs -r -n1 basename -s .py | sort -u | paste -sd'|')"
    [ -z "$modules" ] || git grep -nE "^[[:space:]]*(from[[:space:]]+($modules)[[:space:]]+import|import[[:space:]]+($modules)([^A-Za-z0-9_]|$))" -- 'lib/*.py' 'lib/*.pbs'
}
check "lib/ imports nothing from workflows/" library_imports

# Each workflow carries its own copy of the library's job side, which its
# form sources, made by bin/libcopy and never edited by hand: every imaging
# form's folder has one, and bin/libcopy --check fails each copy that
# differs from lib/ at the commit it records in copied-from, or records a
# commit outside HEAD's history. The one difference it passes is the review
# batch's: a digest map line in the copy's katana.sh naming an author's
# container at that commit, written as its digest alone (#256).
# tests/bin/test_library_copies.sh runs it on fixture repos.
library_copies() {
    local f d
    for f in $(imaging_forms); do
        d="$(dirname "$f")"
        [ -f "$d/lib/copied-from" ] ||
            echo "$d: an imaging form with no copy of the library's job side; make one with bin/libcopy $(basename "$d")"
    done
    "$check_home/bin/libcopy" --check
}
check "workflows' library copies match lib/ at the commit they record" library_copies

# A pull request that changes a workflow's folder after its run proof's
# commit, or with no proof, fails (bin/run-proof's header). Only a pull
# request's CI run is checked, so a push to main never is, nor is a run
# outside CI; bin/run-proof --check <base> checks a branch by hand.
# tests/bin/test_run_proof_check.sh runs it on fixture repos.
check "run proofs of the workflows a pull request changes" "$check_home/bin/run-proof" --check

# iris.rundir names every file in a run directory, so the library and the
# entry scripts use its constants, not a quoted name or path ending in one.
# The names come from its constants, so a new file is covered as it is added.
# tests/bin/test_run_dir_names.sh runs it on fixture trees.
run_dir_names() {
    local names
    [ -f lib/iris/rundir.py ] || return 0
    names="$(sed -nE 's/^[A-Z0-9_]+ = "([^"/]+\.[^"/]+)".*/\1/p' lib/iris/rundir.py | sed 's/\./\\./g' | paste -sd'|')"
    [ -z "$names" ] || git grep -nE "['\"/]($names)['\"]" -- 'lib/iris/*.py' 'workflows/*/src/*.py' ':(exclude)lib/iris/rundir.py'
}
check "run directory file names come from iris.rundir" run_dir_names

# `module load iris` puts module/bin on the PATH (ADR-0003), so it holds
# exactly iris-view and iris-compare, each a relative link to its script
# in bin/, which also holds maintainer tools. Read from git's index, since
# a clone with core.symlinks off checks links out as plain files.
# tests/bin/test_module_commands.sh runs it on fixture repos.
module_commands() {
    local mode blob path name target want=" iris-compare iris-view " got=" "
    while read -r mode blob _ path; do
        name="${path#module/bin/}"
        got+="$name "
        if [ "$mode" != 120000 ]; then echo "$path: not a symlink"; continue; fi
        target=$(git cat-file blob "$blob")
        if [[ "$target" == /* ]]; then echo "$path: links to $target; make it relative (../../bin/$name)"; continue; fi
        [ "$(realpath -ms --relative-to=. "module/bin/$target")" = "bin/$name" ] &&
            [ "$(git ls-files -s "bin/$name" | cut -c1-3)" = 100 ] ||
            echo "$path: links to $target, not to the script bin/$name"
    done < <(git ls-files -s module/bin | tr '\t' ' ')
    [ "$(tr ' ' '\n' <<< "$got" | grep . | sort | tr '\n' ' ' | sed 's/^/ /')" = "$want" ] ||
        echo "module/bin: holds${got% }; it holds iris-view and iris-compare only"
}
check "module commands are iris-view and iris-compare linked into bin/" module_commands
