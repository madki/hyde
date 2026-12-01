#!/bin/sh
# Export the Web build to build/web/ (needs the Godot web export templates installed).
# Close the Godot editor first: project.godot is swapped for a copy without the local-only
# MCP plugin while the export runs, so the plugin never ships in the build. That copy's version
# also gains the commit it was built from ("1.0.0+abc1234", with ".dirty" after it when the tree
# has changes), so a build can say which it is. The file in the repo is put back as it was.
cd "$(dirname "$0")/.." || exit 1
mkdir -p build/web
# A change is a tracked file that differs from the commit. Files git does not track do not
# count, and neither do the MCP plugin's lines in project.godot, which is compared without them.
# Read before project.godot is swapped, so the swap itself is not taken for a change.
commit="$(git rev-parse --short HEAD 2>/dev/null)"
if [ -n "$commit" ]; then
	if ! git diff --quiet HEAD -- . ':(exclude)project.godot' 2>/dev/null \
		|| [ "$(tools/mcp_filter.sh clean < project.godot | git hash-object --stdin)" \
			!= "$(git rev-parse HEAD:project.godot 2>/dev/null)" ]; then
		commit="$commit.dirty"
	fi
fi
backup="$(mktemp)" || exit 1
cp project.godot "$backup"
restore() { cat "$backup" > project.godot; rm -f "$backup"; }
trap restore EXIT
trap 'exit 1' INT TERM
tools/mcp_filter.sh clean < "$backup" \
	| STAMP="$commit" perl -pe 's/^(config\/version="[^"+]+)"/$1+$ENV{STAMP}"/ if $ENV{STAMP} ne ""' > project.godot
GODOT_MCP_DISABLE_SERVER=1 "${GODOT:-godot}" --headless --path . --export-release "Web" build/web/index.html
