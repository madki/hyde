extends SceneTree
## Plays a run again from its log, started by tools/replay.sh: for the developer at a desk,
## not part of the game. User arguments:
##
##   log=<file>      the log, JSON: {version, seed, config, changes, base, moves, at, ...}
##   upto=<n>        play only the first n moves (all of them if not given)
##   out=<file>      write the run as it then stands, as a run's JSON: the game opens it
##                   with `--run=<file>`
##   commit=<hash>   this checkout's commit, to hold the log's version against
##
## Prints the version the log was played on beside this checkout's, the seed, the id of the
## rule changes, the count of moves, each round's end as the replay passes it, and whether
## the replay came to where the log says the run stood (`at`). Nights and rounds are counted
## from 0, as the log counts them. Quits with 1 when a move was refused or the replay
## drifted, naming the move, and when the log or the file to write could not be used.


func _initialize() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var cut := a.find("=")
		if cut > 0:
			args[a.substr(0, cut)] = a.substr(cut + 1)
	var log_path := str(args.get("log", ""))
	var record: Variant = read_log(log_path)
	if record == null:
		print("REPLAY FAILED: no log could be read from %s" % log_path)
		quit(1)
		return
	var upto := -1
	if str(args.get("upto", "")) != "":
		if not str(args.upto).is_valid_int() or int(args.upto) < 0:
			print("REPLAY FAILED: '%s' is not a count of moves" % args.upto)
			quit(1)
			return
		upto = int(args.upto)
	var res := replay(record, upto, GameVersion.text(), str(args.get("commit", "")))
	for line: String in res.lines:
		print(line)
	var code: int = res.code
	var out_path := str(args.get("out", ""))
	if out_path != "":
		if res.run == null:
			print("Nothing written: there is no run.")
		elif write_run(res.run, out_path):
			print("The run after %d moves is written to %s" % [res.n, out_path])
		else:
			print("REPLAY FAILED: the run could not be written to %s" % out_path)
			code = 1
	quit(code)


## The log in a file, or null when the file does not hold one.
static func read_log(file_path: String) -> Variant:
	if file_path == "" or not FileAccess.file_exists(file_path):
		return null
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(file_path)) != OK or not json.data is Dictionary:
		return null
	return json.data


## Plays a log's first `upto` moves, or all of them (`upto` less than 0, or more than there
## are), and tells it. `version` and `commit` are this checkout's. Returns {lines, code, run,
## n, why}: what to print, 0 or 1 to quit with, the run as it then stands (null when the log
## cannot be read), the count of moves made, and what went wrong as RulesReplay.play names
## it: "" nothing, "log", "move" (move n + 1 was refused) or "drift".
static func replay(record: Variant, upto: int = -1, version: String = "", commit: String = "") -> Dictionary:
	var lines: Array[String] = []
	var run := RulesReplay.begin(record)
	if run == null:
		_print(lines, "REPLAY FAILED: this is not a log the rules can play (its seed, changes, base or moves)")
		return {"lines": lines, "code": 1, "run": null, "n": 0, "why": "log"}
	var moves: Array = record.moves
	var count := moves.size() if upto < 0 else mini(upto, moves.size())
	var theirs := str(record.get("version", ""))
	var ours := version if commit == "" else "%s+%s" % [version, commit]
	_print(lines, "version  %s (the log), %s (this checkout)" % [theirs if theirs != "" else "none", ours])
	if theirs != version and theirs != ours:
		_print(lines, "WARNING: the log is of another version; it replays only while the rules have not changed")
	_print(lines, "seed     %d" % int(record.seed) if record.get("base") == null else "seed     from a run in the middle (base), begun with %d" % run.seed0)
	var config := str(record.get("config", ""))
	_print(lines, "config   %s" % (config if config != "" else "none"))
	_print(lines, "moves    %d" % moves.size() if count == moves.size() else "moves    %d, of which %d are played" % [moves.size(), count])
	var at: Variant = record.get("at")
	if at is Dictionary and (at.get("n") is float or at.get("n") is int) and int(at.n) != moves.size():
		_print(lines, "WARNING: the log says it stood after %d moves and holds %d" % [int(at.n), moves.size()])

	var rounds := run.history.size()
	for i in count:
		if not RulesReplay.step(run, moves[i]):
			_print(lines, "REPLAY REFUSED: move %d %s could not be made (%s)" % [i + 1, _told(moves[i]), _where(run)])
			return {"lines": lines, "code": 1, "run": run, "n": i, "why": "move"}
		while rounds < run.history.size():
			_print(lines, _round_line(run.history[rounds], i + 1))
			rounds += 1
		if run.phase == "end" and i == count - 1:
			_print(lines, "the run ended: %s, by %s" % [run.ending, run.ended_by])
	if count < moves.size():
		_print(lines, "REPLAY OK: %d of %d moves made (%s); not held against where the log stood" % [count, moves.size(), _where(run)])
		return {"lines": lines, "code": 0, "run": run, "n": count, "why": ""}
	var problems := _drift(run, at)
	if not problems.is_empty():
		var last := "no move" if count == 0 else "move %d %s" % [count, _told(moves[count - 1])]
		_print(lines, "REPLAY DRIFTED: after %s the replay has %s (%s)" % [last, ", ".join(problems), _where(run)])
		return {"lines": lines, "code": 1, "run": run, "n": count, "why": "drift"}
	_print(lines, "REPLAY OK: all %d moves made, and the run came to where the log stood (%s)" % [count, _where(run)])
	return {"lines": lines, "code": 0, "run": run, "n": count, "why": ""}


# Adds a line to what the caller prints: words only the developer sees.
static func _print(lines: Array[String], line: String) -> void:
	lines.append(line)


## Writes a run as the JSON the game opens with `--run=<file>`. False if it could not be written.
static func write_run(run: RulesRun, file_path: String) -> bool:
	var file := FileAccess.open(file_path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(Rules.to_json(run))
	file.close()
	return true


# One round's end, and the move that ended it.
static func _round_line(entry: Dictionary, move_no: int) -> String:
	var how := str(entry.how)
	if str(entry.get("reason", "")) != "":
		how += " (%s)" % entry.reason
	return "night %d round %d  %-8s %d of %d  as %s, at move %d" % [entry.night, entry.round, how, entry.score, entry.target, entry.stance, move_no]


# A move as the log writes it, a whole number without the fraction JSON reads it with.
static func _told(entry: Variant) -> String:
	return JSON.stringify(_whole(entry))


static func _whole(value: Variant) -> Variant:
	if value is float and value == floor(value) and absf(value) < 9.0e15:
		return int(value)
	if value is Array:
		return value.map(_whole)
	return value


# Where a run stands, in a few words.
static func _where(run: RulesRun) -> String:
	return "night %d round %d, %s, seed %d, score %d" % [run.night, run.round, run.phase, run.seed, run.score]


# How the run differs from where the log says it stood: the generator's state and the
# round's score, as RulesReplay.play holds them. Empty when it came to them.
static func _drift(run: RulesRun, at: Variant) -> Array[String]:
	var out: Array[String] = []
	if not at is Dictionary:
		return ["nothing to be held against: the log does not say where it stood"]
	for key: String in ["seed", "score"]:
		var want: Variant = at.get(key)
		var got: int = run.get(key)
		if not (want is int or want is float and want == floor(want)):
			out.append("no %s in the log to be held against" % key)
		elif int(want) != got:
			out.append("%s %d where the log has %d" % [key, got, int(want)])
	return out
