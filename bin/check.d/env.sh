# shellcheck shell=bash
# shellcheck disable=SC2154 # check_home is set by bin/check
# bin/check's environment rules, sourced by bin/check (its header says how
# a concern file registers its rules): Katana's constants, the environment
# versions in lib/katana.sh's digest map and the published Dockerfiles.
# tests/bin/test_katana_constants.sh and tests/bin/test_env_versions.sh run
# them on fixture trees.

# lib/katana.sh holds Katana's constants for every script that can source
# bash. The copies that must stay literal agree with it: a form's Ruby
# test for the system clone
# (@apps_dir == "<clone>/workflows"), the modulefile's PATH and the form
# tests' SYSTEM_APPS_DIR. No other file under bin/, lib/, module/ or envs/
# in git's index, notes (*.md, *.in) aside, keeps a constant of its own.
# tests/bin/test_katana_constants.sh runs it on fixture trees.
katana_constants() {
    local IRIS_SYSTEM_CLONE IRIS_PYTHON_MODULE IRIS_ENVS_FOLDER IRIS_INSTANCE_CHECKOUT IRIS_DEV_INSTALL f vals
    # shellcheck source=lib/katana.sh
    . lib/katana.sh || return
    # keep <file> <what> <want> <value>...: each <value> is <want>, and there is one.
    keep() {
        local file="$1" what="$2" want="$3" v
        shift 3
        [ $# -gt 0 ] || { echo "$file: no $what (lib/katana.sh has $want)"; return; }
        for v in "$@"; do
            [ "$v" = "$want" ] || echo "$file: $what is $v; lib/katana.sh has $want"
        done
    }
    for f in workflows/*/form.yml.erb; do
        [ -f "$f" ] || continue
        mapfile -t vals < <(tr -d '\r' < "$f" | sed -nE 's/.*@apps_dir[^=]*== "([^"]*)".*/\1/p')
        [ ${#vals[@]} = 0 ] || keep "$f" "the system clone's apps_dir" "$IRIS_SYSTEM_CLONE/workflows" "${vals[@]}"
    done
    mapfile -t vals < <(tr -d '\r' 2>/dev/null < module/modulefiles/iris | sed -nE 's/^prepend-path PATH (.*)$/\1/p')
    keep module/modulefiles/iris "the PATH it prepends" "$IRIS_SYSTEM_CLONE/module/bin" "${vals[@]}"
    for f in workflows/*/tests/*.rb; do
        [ -f "$f" ] || continue
        mapfile -t vals < <(tr -d '\r' < "$f" | sed -nE 's/^ *SYSTEM_APPS_DIR = "([^"]*)".*/\1/p')
        [ ${#vals[@]} = 0 ] || keep "$f" "SYSTEM_APPS_DIR" "$IRIS_SYSTEM_CLONE/workflows" "${vals[@]}"
    done
    # The IRIS instance's checkout's path starts the test instance's too.
    git grep -nF -e "$IRIS_SYSTEM_CLONE" -e "$IRIS_PYTHON_MODULE" -e "$IRIS_ENVS_FOLDER" -e "$IRIS_INSTANCE_CHECKOUT" -e "$IRIS_DEV_INSTALL" -- bin lib module envs ':(exclude)*.md' ':(exclude)*.in' \
        ':(exclude)lib/katana.sh' ':(exclude)module/modulefiles/iris' |
        sed 's/$/  (take it from lib\/katana.sh)/'
}
check "Katana constants match lib/katana.sh" katana_constants

# lib/katana.sh's digest map and lab table (envs/README.md). Each version
# is <env>/<n>, counting up from 1, with its lock in envs/<env>/<n>/, and
# every lock there is in the map; each digest is sha256:<64 hex>, an
# author's container ghcr.io/<login>/iris-env@sha256:<64 hex> (#138), or
# "unpublished" until CI first publishes it. Its entries are bin/digest-map
# entries' (#282), which reads lib/katana.sh and every library copy and
# refuses each line bash would read otherwise, so a refusal fails here with
# the tool's message, naming the file and line; the values it judges are
# lib/katana.sh's. Each lab in the table is a lab section of
# index.html, starting on a version in the map. The researcher tools'
# IRIS_TOOLS_ENV_VERSION and every form's IRIS_ENV_VERSION are in the map,
# published or not: a job stops with one line when its container file is
# missing. A later version may add, change
# or remove packages (ADR-0010): env_version_notes, run by the check but
# printed after its output rather than as its failure, prints a NOTE for
# each one built fresh, from envs/build-kind.sh, which
# also tells the build whether it is a layer or fresh, and from which
# Dockerfile.
# tests/bin/test_env_versions.sh runs it on fixture trees.
env_versions() {
    local v n prev lab f labs vs entries file table key value
    local -A map=() lab_envs=()
    # Sourced for IRIS_TOOLS_ENV_VERSION and the helpers alone; the tables'
    # entries come from bin/digest-map.
    # shellcheck source=lib/katana.sh
    . <(tr -d '\r' < lib/katana.sh) || return
    if ! entries=$("$check_home/bin/digest-map" entries 2>&1); then
        sed 's/^digest-map: //' <<< "$entries"
        return
    fi
    while IFS=$'\t' read -r file _ table key value; do
        [ "$file" = lib/katana.sh ] || continue
        case "$table" in
            digests) map[$key]="$value" ;;
            labs) lab_envs[$key]="$value" ;;
        esac
    done <<< "$entries"
    in_map() { [ -n "$1" ] && [ -n "${map[$1]+x}" ]; }
    mapfile -t vs < <(printf '%s\n' "${!map[@]}" | sort)
    for v in "${vs[@]}"; do
        [ -n "$v" ] || continue
        if ! iris_is_env_version "$v"; then
            echo "lib/katana.sh: $v is not <env>/<n>, with <n> counting from 1"
            continue
        fi
        iris_is_env_digest "${map[$v]}" ||
            echo "lib/katana.sh: $v's digest is ${map[$v]}; give sha256:<64 hex> alone, an author's ghcr.io/<login>/iris-env@sha256:<64 hex>, or unpublished until CI publishes it"
        f="envs/$v/requirements.lock"
        [ -f "$f" ] || { echo "$f: missing, but lib/katana.sh's digest map has $v"; continue; }
        n="${v##*/}"
        [ "$n" -gt 1 ] || continue
        prev="${v%/*}/$((n - 1))"
        in_map "$prev" || { echo "lib/katana.sh: $v has no $prev before it; versions count up from 1"; continue; }
    done
    for f in envs/*/*/requirements.lock; do
        [ -f "$f" ] || continue
        v="${f#envs/}"; v="${v%/requirements.lock}"
        in_map "$v" || echo "$f: $v is not in lib/katana.sh's digest map; add it as [$v]=unpublished"
    done
    labs=$(tr -d '\r' 2>/dev/null < index.html | sed -nE 's/.*class="lab"[^>]* id="([^"]+)".*/\1/p')
    for lab in $(printf '%s\n' "${!lab_envs[@]}" | sort); do
        grep -qxF -- "$lab" <<< "$labs" || echo "lib/katana.sh: the lab table's $lab is no lab section's id in index.html"
        in_map "${lab_envs[$lab]}" ||
            echo "lib/katana.sh: the lab table starts $lab on ${lab_envs[$lab]}, which isn't in the digest map"
    done
    in_map "$IRIS_TOOLS_ENV_VERSION" ||
        echo "lib/katana.sh: IRIS_TOOLS_ENV_VERSION is ${IRIS_TOOLS_ENV_VERSION:-unset}, which isn't in the digest map"
    for f in workflows/*/form.yml.erb; do
        [ -f "$f" ] || continue
        iris_form_pins "$f" | while IFS= read -r v; do
            in_map "$v" || echo "$f: pins $v, which isn't in lib/katana.sh's digest map"
        done
    done
}

# A NOTE, not a failure, for each later version whose lock changes or
# removes a line of the one before it or that carries its own Dockerfile,
# so its author and the maintainer reviewing it see that it is built fresh
# and why.
env_version_notes() {
    local v note
    # shellcheck source=lib/katana.sh
    . <(tr -d '\r' < lib/katana.sh) 2>/dev/null || return 0
    for v in $(printf '%s\n' "${!IRIS_ENV_DIGESTS[@]}" | sort); do
        note="$("$check_home/envs/build-kind.sh" "$v" 2>/dev/null | sed -n 2p)"
        [ -z "$note" ] || echo "NOTE: $note"
    done
}

# env_versions, then its notes, kept in $env_notes rather than printed,
# since check takes any output of the rule as its failure. They print
# after the check's own output, pass or fail, so a failure reads first, and
# only when the check ran, as only then are they written.
env_versions_and_notes() {
    env_versions
    env_version_notes > "$env_notes"
}
env_notes="$(mktemp)"
check "environment versions match the digest map" env_versions_and_notes
cat "$env_notes"
rm -f "$env_notes"

# A published version's Dockerfile is never edited (ADR-0010, #209), so the
# repo holds the recipe of every container a cited run ran in. A version is
# published from the first commit that gives it a digest-map value other
# than unpublished, an author's ghcr.io/<login>/iris-env@sha256:... included,
# since their fork's CI built it from that file; that commit is
# bin/digest-map history's answer, which refuses a line bash would read
# otherwise in any commit, so a padded line fails here with the tool's
# message rather than counting (#282). Frozen from that commit are
# its own Dockerfile, envs/<env>/<n>/Dockerfile beside its lock, and the one
# envs/build-kind.sh names for it in that commit's tree, which for a fresh
# version without its own is an earlier version's, published or not. When
# build-kind.sh prints layer, that is envs/next.Dockerfile, which every
# layer version is built from on the version before it (#241); until a
# layer version is published, that file stays free to edit. Each must match that commit's in the working tree, comment and
# blank lines dropped, so a header can still be corrected; a Dockerfile
# added or removed after it counts as a change. It reads git history, so
# it fails in a shallow clone, whose first commit would stand in for the
# publishing one; CI checks out every commit (fetch-depth: 0).
# tests/bin/test_env_versions.sh runs it on fixture trees.
published_dockerfiles() {
    local v c value since f tree built own history
    local -A frozen published=()
    # shellcheck source=lib/katana.sh
    . <(tr -d '\r' < lib/katana.sh) 2>/dev/null || return 0
    git rev-parse -q --verify HEAD > /dev/null || return 0
    own="a published Dockerfile is never edited, so give your new version its own Dockerfile, beside its lock, rather than edit this one"
    if [ "$(git rev-parse --is-shallow-repository)" = true ]; then
        echo "a shallow clone can't show when each version was published; fetch full history (git fetch --unshallow)"
        return
    fi
    # Each version's publishing commit: its first line in bin/digest-map
    # history whose value isn't unpublished.
    if ! history=$("$check_home/bin/digest-map" history 2>&1); then
        sed 's/^digest-map: //' <<< "$history"
        return
    fi
    while IFS=$'\t' read -r v c value; do
        [ -n "$v" ] && [ "$value" != unpublished ] && [ -z "${published[$v]-}" ] && published[$v]="$c"
    done <<< "$history"
    for v in $(printf '%s\n' "${!IRIS_ENV_DIGESTS[@]}" | sort); do
        iris_is_env_version "$v" || continue
        since="${published[$v]-}"
        [ -n "$since" ] || continue
        # Each frozen file, with the route its failure names.
        frozen=(["envs/$v/Dockerfile"]="$own")
        tree="$(mktemp -d)"
        git archive "$since" envs lib/katana.sh 2>/dev/null | tar -x -C "$tree" 2>/dev/null
        built="$(IRIS_TREE="$tree" "$check_home/envs/build-kind.sh" "$v" 2>/dev/null | sed -n 1p)"
        rm -rf "$tree"
        case "$built" in
            "fresh "*) frozen["${built#fresh }"]="$own" ;;
            layer) frozen[envs/next.Dockerfile]="every layer version is built from it, so it is never edited once one is published, and a version that needs another recipe for its layer carries its own Dockerfile, beside its lock, and is built fresh from it" ;;
        esac
        for f in $(printf '%s\n' "${!frozen[@]}" | sort); do
            [ "$(git show "$since:$f" 2>/dev/null | dockerfile_recipe)" = "$(dockerfile_recipe 2>/dev/null < "$f")" ] ||
                echo "$f: changed since $(git rev-parse --short "$since") published $v; ${frozen[$f]}"
        done
    done
}
# dockerfile_recipe: a Dockerfile on stdin without its comment and blank lines.
dockerfile_recipe() { tr -d '\r' | sed -E '/^[[:space:]]*(#|$)/d'; }
check "published Dockerfiles are unchanged" published_dockerfiles

