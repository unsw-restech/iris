# shellcheck shell=bash
# shellcheck disable=SC2154 # check_home is set by bin/check
# bin/check's form and manifest rules: each workflow's form.yml.erb and
# manifest.yml, as OpenComposer serves them. Sourced by bin/check, whose
# header says how a rule is registered and calls a tool.
# tests/bin/test_forms.sh, tests/bin/test_imaging_forms.sh and
# tests/bin/test_manifest_description.sh run them on fixture trees.

usage_tags() {
    local f d
    for f in workflows/*/form.yml.erb; do
        d=$(basename "$(dirname "$f")")
        grep -qx "  #PBS -A iris-$d" <<< "$(tr -d '\r' < "$f")" || echo "$f: no '#PBS -A iris-$d'"
    done
}
check "usage tag matches the folder" usage_tags

# Print form lines that break a rule, by top-level section: no heredoc in
# script: (every line there stays indented), no Ruby #{} in check: (it
# collides with OpenComposer's own substitution). An imaging form's script
# carries its entry script in one, so the rendered-form checks hold its
# heredoc rule instead.
form_sections() {
    local f imaging
    for f in workflows/*/form.yml.erb; do
        imaging=0; grep -qxF "$f" <<< "$(imaging_forms)" && imaging=1
        tr -d '\r' < "$f" | awk -v f="$f" -v imaging="$imaging" '
            /^[A-Za-z_]+:/ { sec = $1 }
            sec == "script:" && /<</ && !imaging { print f ":" NR ": heredoc in script: (build files with printf '%s\\n')" }
            sec == "check:" && /#\{/ { print f ":" NR ": #{} in check: (use + concatenation)" }'
    done
}
check "form script: and check: sections" form_sections

# Ruby renders the forms as OpenComposer does; without it a rule that needs
# it fails, so a local pass means what a CI pass does.
need_ruby() {
    command -v ruby > /dev/null ||
        { echo "ruby not found: install it once with sudo apt install ruby"; return 1; }
}

# Each imaging form's rendered script, its editable_region and its page
# hold the parts lib/tests/imaging_form.rb's header lists (ADR-0006, #161),
# and lib/tests/test_imaging_form.rb breaks each one.
rendered_scripts() {
    need_ruby || return
    # shellcheck disable=SC2046 # one word per path
    [ -z "$(imaging_forms)" ] || ruby "$check_home/lib/tests/imaging_form.rb" $(imaging_forms)
}
check "imaging forms' rendered scripts" rendered_scripts

# Every form's select, radio and checkbox names its default by an option's
# label, and no script line names a checkbox or multi_select as #{:field},
# whose line drops with nothing chosen, colon or not (#184).
# lib/tests/form_fields.rb holds the rules and lib/tests/test_form_fields.rb
# breaks each one.
form_fields() {
    need_ruby || return
    ruby "$check_home/lib/tests/form_fields.rb" workflows/*/form.yml.erb
}
check "form fields" form_fields

# The Ruby tests that need only Ruby and git; those needing /srv/scratch
# (each workflow's tests/test_form.rb) run in bin/katana-test. They test
# this clone's form tools, the ones the rules above call, so they run from
# this clone whatever tree the rules read, and a fixture tree needs none.
ruby_tests() {
    local t out
    need_ruby || return
    (
        cd "$check_home" || exit
        for t in lib/tests/test_*.rb; do
            [ -f "$t" ] || continue
            out="$(ruby "$t" 2>&1)" || { echo "$t:"; echo "$out" | tail -40; }
        done
    )
}
check "rendered-form tests" ruby_tests

# hello-world's job runs its own clone's code too: CODE comes from
# @apps_dir, guarded because OpenComposer re-reads the form on submit with
# @apps_dir unset. The rendered-form checks cover the imaging forms.
code_guard() {
    local f form
    for f in workflows/*/form.yml.erb; do
        grep -qxF "$f" <<< "$(imaging_forms)" && continue
        form="$(tr -d '\r' < "$f")"
        grep -qxF '<% code = @apps_dir ? File.expand_path(File.join(@apps_dir, @OC_DIR_NAME)) : "" %>' <<< "$form" &&
            grep -qxF '  CODE="<%= code %>"' <<< "$form" || echo "$f"
    done
}
check "other forms set CODE from a guarded @apps_dir" code_guard

# Local icon files don't resolve with an absolute apps_dir.
manifest_icons() {
    local f
    for f in workflows/*/manifest.yml; do
        grep -qE '^icon: bi-[a-z0-9-]+$' <<< "$(tr -d '\r' < "$f")" || echo "$f"
    done
}
check "manifests use a built-in bi- icon" manifest_icons

# OpenComposer's form writes a manifest's description into the page as raw
# HTML, so the browser takes a <placeholder> for a tag and drops it (#220).
# Only the parsed description counts, so a < in a YAML comment passes.
# tests/bin/test_manifest_description.sh runs it on fixture trees.
manifest_descriptions() {
    need_ruby || return
    ruby -ryaml -e '
        ARGV.select { |f| File.file?(f) }.each do |f|
            begin
                manifest = YAML.safe_load(File.read(f))
            rescue Psych::Exception => e
                puts "#{f}: not readable as YAML: #{e.message}"
                next
            end
            next unless manifest.is_a?(Hash) && manifest["description"].to_s.include?("<")
            puts "#{f}: the description holds <, and the form treats the description as HTML; spell a placeholder {like this}"
        end' workflows/*/manifest.yml
}
check "manifest descriptions hold no <" manifest_descriptions
