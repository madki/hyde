#!/bin/sh
# Play a run again from its log, headless, and say whether it came to where the log stood.
# Prints the log's version beside this checkout's, the seed, the rule changes' id, the count
# of moves and each round's end (nights and rounds counted from 1, as on the screen). Exits non-zero when a
# move was refused or the replay drifted, naming the move.
# Usage: tools/replay.sh <log.json> [upto] [--out=<file>]
#        upto          play only the first `upto` moves
#        --out=<file>  write the run as it then stands; open it with
#                      tools/shot.sh /abs/out.png --run=<file>, or godot --path . -- --run=<file>
#        REPLAY_TIMEOUT=seconds tools/replay.sh ...   (time limit of each step, 120 by default)
here="$(pwd)"
# A path as the caller gave it, made whole before the folder changes.
whole() {
	case "$1" in
		/*|res://*|user://*) printf '%s' "$1" ;;
		*) printf '%s/%s' "$here" "$1" ;;
	esac
}
log_file=""
upto=""
out=""
for a in "$@"; do
	case "$a" in
		--out=*) out="$(whole "${a#--out=}")" ;;
		-*) echo "Usage: tools/replay.sh <log.json> [upto] [--out=<file>]"; exit 2 ;;
		*)
			if [ -z "$log_file" ]; then log_file="$(whole "$a")"
			elif [ -z "$upto" ]; then upto="$a"
			else echo "Usage: tools/replay.sh <log.json> [upto] [--out=<file>]"; exit 2
			fi ;;
	esac
done
if [ -z "$log_file" ]; then
	echo "Usage: tools/replay.sh <log.json> [upto] [--out=<file>]"
	exit 2
fi
cd "$(dirname "$0")/.." || exit 1
godot="${GODOT:-godot}"
limit="${REPLAY_TIMEOUT:-120}"
tmp="$(mktemp)"
pid=""
trap '[ -n "$pid" ] && kill -9 "$pid" 2>/dev/null; rm -f "$tmp"' EXIT
trap 'exit 1' INT TERM

# Runs Godot headless with the given arguments, its output in the temporary file, and stops
# it if it takes longer than the time limit. Sets `code` to its exit code and `timed_out`.
run_godot() {
	GODOT_MCP_DISABLE_SERVER=1 "$godot" --headless --path . "$@" >"$tmp" 2>&1 &
	pid=$!
	ticks=0
	timed_out=0
	while kill -0 "$pid" 2>/dev/null; do
		if [ "$ticks" -ge $((limit * 5)) ]; then
			kill -9 "$pid" 2>/dev/null
			timed_out=1
			break
		fi
		sleep 0.2
		ticks=$((ticks + 1))
	done
	wait "$pid" 2>/dev/null
	code=$?
	pid=""
}

# Bring the list of script classes up to date when a script is newer than it.
classes=".godot/global_script_class_cache.cfg"
if [ ! -f "$classes" ] || [ -n "$(find scripts -name '*.gd' -newer "$classes" 2>/dev/null | head -n 1)" ]; then
	run_godot --import
	if [ "$timed_out" = 1 ] || [ "$code" -ne 0 ]; then
		cat "$tmp"
		echo "REPLAY FAILED: the import did not finish"
		exit 1
	fi
	[ -f "$classes" ] && touch "$classes"
fi

commit="$(git rev-parse --short HEAD 2>/dev/null)"
run_godot -s res://scripts/replay_log.gd -- "log=$log_file" "upto=$upto" "out=$out" "commit=$commit"
# The engine's own first lines are left out.
grep -Ev '^(Godot Engine v|OpenGL API |Vulkan |Metal |$)' "$tmp"
if [ "$timed_out" = 1 ]; then
	echo "REPLAY FAILED: no result after ${limit}s, stopped"
	exit 1
fi
if grep -Eq 'SCRIPT ERROR|Parse Error|Compile Error' "$tmp"; then
	echo "REPLAY FAILED: a script error was printed"
	exit 1
fi
if [ "$code" -eq 0 ] && ! grep -q '^REPLAY OK' "$tmp"; then
	echo "REPLAY FAILED: the replay did not say how it went"
	exit 1
fi
exit "$code"
