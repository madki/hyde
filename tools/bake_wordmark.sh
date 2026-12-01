#!/bin/sh
# Re-bake the game's name for the title street, art/bg/title_wordmark.png, from the name's
# masks in studio/wordmark/ and the font in studio/fonts/ (studio/wordmark_bake.gd says how).
# Desktop only. Takes about a minute.
# Usage: tools/bake_wordmark.sh [--frames=/abs/dir]   then run tools/check.sh
# The bake renders in a window, and macOS stops drawing windows while the display sleeps, so
# keep it awake for the duration.
cd "$(dirname "$0")/.." || exit 1
if command -v caffeinate >/dev/null 2>&1; then caffeinate -u -d -t 120 >/dev/null 2>&1 & fi
GODOT="${GODOT:-godot}"
GODOT_MCP_DISABLE_SERVER=1 exec "$GODOT" --path . res://studio/wordmark_bake.tscn -- "$@"
