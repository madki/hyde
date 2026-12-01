class_name RunLog
extends RefCounted
## The log of one run, and its file: the seed, the numbers the run was made with and its moves
## in order, which is enough to play the run again (RulesReplay). Data and files only: it
## sends nothing and has no clock of its own.
##
## A log's file is `<dir>/<id>.json`: the text of body(), with `acked` and `acked_ended`
## beside it for whoever sends the log. A log that is missing, broken or of another run never
## stops a run being taken up: a new log begins from the run as it stands (`base`).
##
## Nothing here can stop play. A file or a folder that cannot be read, written or removed is a
## warning and nothing more.
##
## The run calls `hear` through RulesRun.heard, which does not hold the log: whoever begins a
## log or takes one up keeps it for as long as the run is played.

## Where the logs are kept. A test points it elsewhere.
static var dir := "user://runlogs"

## The version of a log's shape.
const VERSION := 1
## A log over this many characters hears no more moves.
const FULL_CHARS := 150000
## A file over this many bytes is not read as a log.
const FILE_CHARS := 200000
## How many logs tidy leaves in the folder.
const KEPT := 10

## The log's id: 32 hex digits.
var id := ""
## The player's id, as the log was begun with.
var player := ""
## The game's version when the log was begun.
var version := ""
## The machine's kind: OS.get_name(), in lower case.
var platform := ""
## The seed the run began with.
var seed := 0
## The id of the rule changes the run was made with, "" for none.
var config := ""
## The numbers the run was made with, {} for none.
var changes := {}
## Null, or the run as plain data when the log begins in the middle of a run.
var base: Variant = null
## The id of the log this one follows, when it begins in the middle of a run and one is known.
var after := ""
## The moves, from the start or from `base`, as RulesRun.heard gives them.
var moves: Array = []
## Where the run stood when it was last marked: {n, seed, night, round, phase, stance, score}.
## `n` is the count of moves then, `seed` the generator's state.
var at := {}
## "playing" or "ended".
var state := "playing"
## The run's ending and what ended it, once it has ended.
var ending: Variant = null
var ended_by: Variant = null
## Seconds the run has been on the table, all sittings.
var secs := 0
## True once the log is too long to hear more moves.
var full := false
## For the sender: the `at.n` the server last confirmed, -1 for never, and whether it has
## confirmed the run's end.
var acked := -1
var acked_ended := false
## Set true, the log is done with for good: it hears and marks nothing more, and its file is
## never written again.
var dead := false

# The length of the log's text, near enough: measured once, then added to with each move.
var _chars := 0
# True once a move was made that the log could not take: `at` then stays where it was.
var _missed := false


## A new log for a run that is beginning, heard from here on.
static func begin(run: RulesRun, player_id: String, game_version: String, config_id: String = "", run_changes: Dictionary = {}) -> RunLog:
	var record := _new_log(run, player_id, game_version)
	record.config = config_id
	record.changes = _whole(run_changes.duplicate(true))
	record._measure()
	return record


## The log of a run that is taken up again: the one in `dir` that is playing and stands where
## the run stands now, which keeps the player it was begun with. When there is none, for any
## reason, a new log that begins from the run as it stands, following the newest log of the
## run's seed when one is known.
static func take_up(run: RulesRun, player_id: String, game_version: String) -> RunLog:
	if run == null:
		return _new_log(null, player_id, game_version)
	# The newest file first, and no file read past the log that is gone on with: the run's own
	# log is nearly always the newest.
	var files: Array = []
	for path: String in _paths():
		files.append([FileAccess.get_modified_time(path), path])
	files.sort_custom(func(a: Array, b: Array) -> bool:
		return a[0] > b[0] if a[0] != b[0] else a[1] < b[1])
	var found: Dictionary = {}
	var before: Dictionary = {}
	for entry: Array in files:
		var data := _read(entry[1])
		if data.is_empty() or data.state != "playing" or data.seed != run.seed0:
			continue
		if before.is_empty():
			before = data
		if _goes_on(data, run, game_version):
			found = data
			break
	var record: RunLog
	if not found.is_empty():
		record = _from(found)
		# Moves heard after the run was last at rest were not kept by the run: they go.
		record.moves.resize(int(record.at.n))
		record._measure()
	else:
		record = _new_log(run, player_id, game_version)
		record.base = _whole(run.to_dict())
		if not before.is_empty():
			record.after = before.id
			record.config = before.config
			record.changes = _whole(before.changes)
			record.secs = before.secs
		record._measure()
	run.heard = record.hear
	return record


## Adds a move. Nothing else: no file, no reading of the run.
func hear(entry: Variant) -> void:
	if dead:
		return
	if full:
		_missed = true
		return
	var move: Variant = entry.duplicate(true) if entry is Array else entry
	moves.append(move)
	_chars += JSON.stringify(move).length() + 1
	if _chars > FULL_CHARS:
		full = true


## Sets where the run stands, how long it has been played and whether it has ended. Called
## when the run is at rest and when it ends.
func mark(run: RulesRun, seconds: int) -> void:
	if run == null or dead:
		return
	if _missed:
		# The log ends at the last place it knows whole.
		if at.n < moves.size():
			moves.resize(at.n)
	else:
		at = _place(run, moves.size())
	secs = seconds
	state = "ended" if run.ending != null else "playing"
	ending = run.ending
	ended_by = run.ended_by


## Writes the log's file: beside it, then renamed over it, so a write cut short leaves the
## file before it.
func keep() -> void:
	if dead:
		return
	if not DirAccess.dir_exists_absolute(dir) and DirAccess.make_dir_recursive_absolute(dir) != OK:
		push_warning("The run's log could not be kept: no folder %s" % dir)
		return
	var data := _data()
	data["acked"] = acked
	data["acked_ended"] = acked_ended
	var text := JSON.stringify(data)
	var path := dir.path_join(id + ".json")
	var aside := path + ".new"
	if not _write(aside, text):
		push_warning("The run's log could not be kept: %s" % error_string(FileAccess.get_open_error()))
		return
	if DirAccess.rename_absolute(aside, path) != OK:
		# Where a rename over a file is refused, the log is written in place instead.
		DirAccess.remove_absolute(aside)
		if not _write(path, text):
			push_warning("The run's log could not be kept: %s" % error_string(FileAccess.get_open_error()))


## The log as text (JSON), as it is sent: without `acked` and `acked_ended`.
func body() -> String:
	return JSON.stringify(_data())


## Clears the folder of what need not be kept: files that do not read as logs, files too
## long, ended logs the server has whole (acked at their `at.n`), and the oldest beyond ten.
## A log still playing is the kept run's own, to be gone on with when that run is taken up:
## it stays, confirmed or not, unless `runs_over`, which says a new run has begun and no run
## but the current log's can be taken up any more. A playing log the server has whole then
## goes too; one it has not stays to be sent. The current log is never removed.
static func tidy(current_id: String = "", runs_over: bool = false) -> void:
	var others: Array = []
	var room := KEPT
	for entry: Dictionary in _logs(true):
		var data: Dictionary = entry.data
		if data.id == current_id:
			room -= 1
		elif data.acked == data.at.n and (runs_over or data.state == "ended"):
			_remove(entry.path)
		else:
			others.append(entry)
	# Newest first.
	others.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.time > b.time if a.time != b.time else a.path < b.path)
	for i in range(maxi(room, 0), others.size()):
		_remove(others[i].path)


## The kept log of this id, or null when its file is not there or is not a log.
static func kept(id: String) -> RunLog:
	if not _is_id(id):
		return null
	var path := dir.path_join(id + ".json")
	if not FileAccess.file_exists(path):
		return null
	var data := _read(path)
	return null if data.is_empty() else _from(data)


## The ids of the files in `dir` that are named as logs are, the oldest written first. No
## file is read: one of them may not be a log.
static func kept_ids() -> Array[String]:
	var rows: Array = []
	for path: String in _paths():
		var id := path.get_file().get_basename()
		if path.ends_with(".json") and _is_id(id):
			rows.append([FileAccess.get_modified_time(path), id])
	rows.sort_custom(func(a: Array, b: Array) -> bool:
		return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])
	var ids: Array[String] = []
	for row: Array in rows:
		ids.append(row[1])
	return ids


## Removes the file of the log of this id, when there is one.
static func remove(id: String) -> void:
	if not _is_id(id):
		return
	var path := dir.path_join(id + ".json")
	if FileAccess.file_exists(path):
		_remove(path)


## Removes every file in `dir`.
static func forget_all() -> void:
	for path: String in _paths():
		_remove(path)


# ---------- the log as data ----------

# A new log of this run as it stands, with nothing heard yet, and the run's moves heard by it.
static func _new_log(run: RulesRun, player_id: String, game_version: String) -> RunLog:
	var record := RunLog.new()
	record.id = _new_id()
	record.player = player_id
	record.version = game_version
	record.platform = OS.get_name().to_lower()
	if run != null:
		record.seed = run.seed0
		record.at = _place(run, 0)
		record.state = "ended" if run.ending != null else "playing"
		record.ending = run.ending
		record.ended_by = run.ended_by
		run.heard = record.hear
	else:
		record.at = {"n": 0, "seed": 0, "night": 0, "round": 0, "phase": "", "stance": "", "score": 0}
	record._measure()
	return record


# 16 random bytes as hex.
static func _new_id() -> String:
	var bytes := Crypto.new().generate_random_bytes(16)
	if bytes.size() == 16:
		return bytes.hex_encode()
	var text := ""
	for i in 4:
		text += "%08x" % randi()
	return text


# Where a run stands, after `n` moves of a log.
static func _place(run: RulesRun, n: int) -> Dictionary:
	return {
		"n": n,
		"seed": run.seed,
		"night": run.night,
		"round": run.round,
		"phase": run.phase,
		"stance": run.stance,
		"score": run.score,
	}


# The log's fields as they are sent.
func _data() -> Dictionary:
	var data := {
		"v": VERSION,
		"id": id,
		"player": player,
		"version": version,
		"platform": platform,
		"seed": seed,
		"config": config,
		"changes": changes,
		"base": base,
		"after": after,
		"moves": moves,
		"at": at,
		"state": state,
		"ending": ending,
		"ended_by": ended_by,
		"secs": secs,
	}
	if full:
		data["full"] = true
	return data


func _measure() -> void:
	_chars = body().length()
	if _chars > FULL_CHARS:
		full = true


# A log from the data of its file, which _read has found whole.
static func _from(data: Dictionary) -> RunLog:
	var record := RunLog.new()
	record.id = data.id
	record.player = data.player
	record.version = data.version
	record.platform = data.platform
	record.seed = data.seed
	record.config = data.config
	record.changes = _whole(data.changes)
	record.base = _whole(data.base)
	record.after = data.after
	record.moves = _whole(data.moves)
	record.at = data.at
	record.state = data.state
	record.ending = data.ending
	record.ended_by = data.ended_by
	record.secs = data.secs
	record.full = data.full
	record.acked = data.acked
	record.acked_ended = data.acked_ended
	return record


# Whether the log of this data can go on as the log of the run: made by this version of the
# game, with room for more moves, and standing where the run stands now.
static func _goes_on(data: Dictionary, run: RulesRun, game_version: String) -> bool:
	if data.full or data.version != game_version:
		return false
	var place: Dictionary = data.at
	if place.n < 0 or place.n > data.moves.size():
		return false
	var now := _place(run, place.n)
	for key: String in now:
		if place[key] != now[key]:
			return false
	return true


# ---------- files ----------

# The paths of the files in `dir`: none when there is no such folder.
static func _paths() -> Array[String]:
	var paths: Array[String] = []
	if not DirAccess.dir_exists_absolute(dir):
		return paths
	var folder := DirAccess.open(dir)
	if folder == null:
		return paths
	for name: String in folder.get_files():
		paths.append(dir.path_join(name))
	return paths


# The logs in `dir`, each as {path, time, data}: the file, when it was last written, and its
# data. A file that does not read as a log is left out, and removed when `clearing`.
static func _logs(clearing: bool = false) -> Array:
	var logs: Array = []
	for path: String in _paths():
		var data := _read(path)
		if data.is_empty():
			if clearing:
				_remove(path)
			continue
		logs.append({"path": path, "time": FileAccess.get_modified_time(path), "data": data})
	return logs


# The data of the log in a file, whole numbers as ints but in its moves, base and changes,
# `full`, `acked` and `acked_ended` always there. {} for a file that cannot be read, is too long, or is not a log named as its
# file is.
static func _read(path: String) -> Dictionary:
	if not path.ends_with(".json"):
		return {}
	# Judged by its length before it is opened: a file too long is never read.
	var length := FileAccess.get_size(path)
	if length <= 0 or length > FILE_CHARS:
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var bytes := file.get_buffer(length)
	file.close()
	var text := _text(bytes)
	if text == "":
		return {}
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		return {}
	# The moves, the base and the changes are left as JSON gives them: _from makes their whole
	# numbers ints for the one log that is gone on with, as going through them all is slow.
	var data: Dictionary = json.data
	for key: Variant in data:
		if key != "moves" and key != "base" and key != "changes":
			data[key] = _whole(data[key])
	if data.get("v") is not int or data.v != VERSION:
		return {}
	for key: String in ["id", "player", "version", "platform", "config", "after", "state"]:
		if data.get(key) is not String:
			return {}
	if data.id != path.get_file().get_basename() or not _is_id(data.id):
		return {}
	if data.state != "playing" and data.state != "ended":
		return {}
	if data.get("seed") is not int or data.get("secs") is not int:
		return {}
	if data.get("changes") is not Dictionary or data.get("moves") is not Array:
		return {}
	if data.get("base") != null and data.base is not Dictionary:
		return {}
	var place: Variant = data.get("at")
	if place is not Dictionary:
		return {}
	for key: String in ["n", "seed", "night", "round", "score"]:
		if place.get(key) is not int:
			return {}
	for key: String in ["phase", "stance"]:
		if place.get(key) is not String:
			return {}
	for key: String in ["base", "ending", "ended_by"]:
		if not data.has(key):
			data[key] = null
	data["full"] = data.get("full") is bool and data.full
	data["acked"] = data.acked if data.get("acked") is int else -1
	data["acked_ended"] = data.get("acked_ended") is bool and data.acked_ended
	return data


# Whether the text is 32 hex digits.
static func _is_id(text: String) -> bool:
	return text.length() == 32 and text.is_valid_hex_number() and not text.begins_with("-") and not text.begins_with("+")


# The bytes as text, "" when they are not text in UTF-8. A log is nearly always plain ASCII,
# which is told without looking at each byte: read as one character a byte, it is as long in
# UTF-8 as it was.
static func _text(bytes: PackedByteArray) -> String:
	var plain := bytes.get_string_from_ascii()
	if plain.to_utf8_buffer().size() == bytes.size() and plain.length() == bytes.size():
		return plain
	return bytes.get_string_from_utf8() if _is_utf8(bytes) else ""


# Whether the bytes are text in UTF-8, so that reading them as text prints no error.
static func _is_utf8(bytes: PackedByteArray) -> bool:
	var i := 0
	var size := bytes.size()
	while i < size:
		var b := bytes[i]
		var more := 0
		if b == 0:
			return false
		elif b < 0x80:
			more = 0
		elif b >= 0xC2 and b < 0xE0:
			more = 1
		elif b >= 0xE0 and b < 0xF0:
			more = 2
		elif b >= 0xF0 and b < 0xF5:
			more = 3
		else:
			return false
		if i + more >= size:
			return false
		for j in more:
			if bytes[i + 1 + j] & 0xC0 != 0x80:
				return false
		i += more + 1
	return true


# Writes the text to the file. False when the file could not be opened.
static func _write(path: String, text: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(text)
	file.close()
	return true


static func _remove(path: String) -> void:
	if DirAccess.remove_absolute(path) != OK:
		push_warning("A file of the runs' logs could not be removed: %s" % path.get_file())


# The data with every whole number an int, as JSON has one kind of number.
static func _whole(value: Variant) -> Variant:
	match typeof(value):
		TYPE_FLOAT:
			var f: float = value
			return int(f) if f == floor(f) and absf(f) < 9.0e15 else f
		TYPE_ARRAY:
			var list: Array = value
			for i in list.size():
				list[i] = _whole(list[i])
		TYPE_DICTIONARY:
			var map: Dictionary = value
			for key: Variant in map:
				map[key] = _whole(map[key])
	return value
