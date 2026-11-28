#!/bin/sh
# Report the string tables under text/: per file, in row order, each row's key, length, limit
# and OVER when it runs past it, and for the story the seconds the pen takes to write each
# line; then the count over the limit in each file. Writes nothing to disk.
# Usage: tools/text.sh
cd "$(dirname "$0")/.." || exit 1
log="$(mktemp)"
trap 'rm -f "$log"' EXIT
GODOT_MCP_DISABLE_SERVER=1 perl -e 'alarm 120; exec @ARGV' "${GODOT:-godot}" --headless --path . \
	-s res://tools/text_report.gd >"$log" 2>&1
code=$?
# Only the report: the engine's own lines and errors are shown when it fails.
if [ "$code" -ne 0 ] || ! grep -q '^== over the limit' "$log"; then
	cat "$log"
	echo "TEXT REPORT FAILED"
	exit 1
fi
sed -n '/^== text\//,$p' "$log" | grep -v '^ERROR\|^   at:'
