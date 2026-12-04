#!/bin/bash
# bin/check's form and manifest rules that tests/bin/test_imaging_forms.sh
# and tests/bin/test_manifest_description.sh leave out, against throwaway
# site trees holding hello-world's form and manifest. Prints each failed
# case and nothing on success.
#
#   tests/bin/test_forms.sh
#
# bin/check name: forms test

cd "$(dirname "$(readlink -f "$0")")/../.." || exit 1
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
. tests/bin/lib.sh

# form_tree <case> [<folder>]: a site whose workflows/<folder>/, by default
# hello-world, holds hello-world's form and manifest.
form_tree() {
    local tree="$scratch/$1" folder="${2:-hello-world}"
    site_tree "$tree"
    mkdir -p "$tree/workflows/$folder"
    cp workflows/hello-world/form.yml.erb workflows/hello-world/manifest.yml "$tree/workflows/$folder/"
}

form_tree clean
for name in "usage tag matches the folder" "other forms set CODE from a guarded @apps_dir" \
    "manifests use a built-in bi- icon" "form fields"; do
    expect pass "$scratch/clean" "$name"
done

# The usage tag names the folder, the OnDemand URL segment.
form_tree renamed hello
expect fail "$scratch/renamed" "usage tag matches the folder"

# OpenComposer re-reads the form on submit with @apps_dir unset.
form_tree unguarded
sed -i 's/@apps_dir ? File.expand_path(File.join(@apps_dir, @OC_DIR_NAME)) : ""/File.expand_path(File.join(@apps_dir, @OC_DIR_NAME))/' \
    "$scratch/unguarded/workflows/hello-world/form.yml.erb"
expect fail "$scratch/unguarded" "other forms set CODE from a guarded @apps_dir"

# A local icon file doesn't resolve with an absolute apps_dir.
form_tree local-icon
sed -i 's/^icon: .*/icon: icon.png/' "$scratch/local-icon/workflows/hello-world/manifest.yml"
expect fail "$scratch/local-icon" "manifests use a built-in bi- icon"

# A select's default names an option by its label, not its value.
form_tree value-default
sed -i 's/^    value: "4 GB"/    value: "4gb"/' "$scratch/value-default/workflows/hello-world/form.yml.erb"
expect fail "$scratch/value-default" "form fields"

# The rendered-form tests test this clone's form tools, which the rules
# call, so a tree's own Ruby tests are not run.
form_tree own-tests
mkdir -p "$scratch/own-tests/lib/tests"
echo 'exit 1' > "$scratch/own-tests/lib/tests/test_broken.rb"
expect pass "$scratch/own-tests" "rendered-form tests"
