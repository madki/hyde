class_name RunSender
extends RefCounted
## When the rule changes are asked for and when a run's log is sent. It has no node, no timer
## and no request of its own: it is given a transport to call and is told the time, so it can
## be driven without a frame passing.
##
## `transport` is called as `transport.call(method, url, body, timeout_secs, done)`, and
## `done.call(status, text)` is to come later, once, with status 0 for no answer. The time is
## seconds since the start, given to `step` every frame; an answer is taken to come at the
## time `step` last gave.
##
## Nothing here can stop or slow play. Whatever the transport answers, the worst is a log not
## sent. `step` reads no file and builds no text unless a send is due, and then reads one file
## at most.

## Seconds the server is given to answer a question for the rule changes.
const CONFIG_TIMEOUT := 4.0
## The rule changes are not asked for again within this many seconds.
const CONFIG_EVERY := 60.0
## Seconds the server is given to answer a log.
const SEND_TIMEOUT := 8.0
## A log is sent this many seconds after the first change not yet sent.
const SEND_AFTER := 20.0
## Seconds before a send is tried again, after each send in a row that failed: the last one
## from then on.
const WAITS: Array[float] = [30.0, 60.0, 120.0, 300.0]
## The longest answer to a log that is read.
const MAX_ANSWER := 4096

## The server's address, with no slash at its end. While it is empty the transport is never
## called.
var endpoint := ""
## The game's version, sent when the rule changes are asked for.
var version := ""
## Makes the requests: see above.
var transport := Callable()
## Set false, no log is sent, and the answer to one that is out is dropped. The rule changes
## are asked for all the same.
var on := true:
	set(value):
		if on and not value and _out != 0:
			_give_up_out()
		on = value
## The log of the run that is played, or null. Setting another forgets what was due for the
## one before: its file, if it is not confirmed, is sent with the other kept logs.
var current: RunLog = null:
	set(value):
		if value == current:
			return
		current = value
		_due = INF
		_listed = false

# The time `step` last gave.
var _now := 0.0
# Counts the requests made: each answer is known by the number of its request, so one that
# comes late or twice is told apart.
var _serial := 0

# The number of the question for the rule changes that is out, 0 for none.
var _config_out := 0
# The rule changes are not asked for before this time.
var _config_next := -INF
var _config_id := ""
var _changes := {}
# True once the server has asked for no logs in this sitting.
var _stopped := false

# The number of the send that is out, 0 for none, with the log it carries, whether that was
# sent as ended, and when it was due if it is the current log.
var _out := 0
var _out_log: RunLog = null
var _out_ended := false
var _out_due := INF
# When the current log is due to be sent: INF while it has no change not yet sent.
var _due := INF
# Nothing is sent before this time, and how many sends in a row have failed.
var _hold_until := -INF
var _fails := 0
# The ids of the kept logs still to be looked at, oldest first, and whether the folder has
# been listed since it was last worth listing.
var _kept: Array[String] = []
var _listed := false
# The ids of logs that are not sent again in this sitting: confirmed, refused, or not logs.
var _done := {}


func _init(to_endpoint: String = "", game_version: String = "", by: Callable = Callable()) -> void:
	endpoint = to_endpoint
	version = game_version
	transport = by


# ---------- the rule changes ----------

## Asks the server for the rule changes, unless they were asked for within the last minute
## or a question is still out. True when the question was made.
func ask_config(now: float) -> bool:
	_now = now
	if _config_out != 0 or now < _config_next or not _can_call():
		return false
	_serial += 1
	_config_out = _serial
	_config_next = now + CONFIG_EVERY
	transport.call("GET", "%s/config?v=%s" % [endpoint, version.uri_encode()], "", CONFIG_TIMEOUT, _on_config.bind(_serial))
	return true


## The rule changes of the last good answer of this sitting, {} for none: as Rules.new_run
## takes them.
func changes() -> Dictionary:
	return _changes.duplicate(true)


## The id of those rule changes, "" for none.
func config_id() -> String:
	return _config_id


## True once the server has asked for no logs in this sitting.
func stopped() -> bool:
	return _stopped


func _on_config(status: Variant, text: Variant, serial: int) -> void:
	if serial != _config_out:
		return
	_config_out = 0
	if _status(status) != 200 or text is not String:
		return
	var got := RemoteDials.read(text)
	if not got.ok:
		return
	_config_id = got.id
	_changes = got.changes
	if not got.send:
		_stopped = true


# ---------- the logs ----------

## Says the current log has changed. It is sent 20 seconds after the first change not yet
## sent, or as soon as may be when `at_once`.
func note(now: float, at_once: bool = false) -> void:
	_now = now
	if current == null or _done.has(current.id):
		return
	_due = minf(_due, now if at_once else now + SEND_AFTER)


## Called every frame with the time. Sends what is due, one request at a time: the current
## log first, then the kept logs the server has not confirmed whole, oldest first.
func step(now: float) -> void:
	_now = now
	if _out != 0 or not on or _stopped or now < _hold_until or not _can_call():
		return
	if current != null and now >= _due:
		_send(current)
		return
	if not _listed:
		_list_kept()
		return
	if _kept.is_empty():
		return
	# One file a step, and each file once a sitting.
	var id: String = _kept.pop_front()
	if _done.has(id) or (current != null and current.id == id):
		return
	var record := _kept_log(id)
	if record == null or record.acked == record.at.n:
		_done[id] = true
		return
	_send(record)


func _can_call() -> bool:
	return endpoint != "" and transport.is_valid()


func _send(record: RunLog) -> void:
	_serial += 1
	_out = _serial
	_out_log = record
	_out_ended = record.state == "ended"
	_out_due = INF
	if record == current:
		_out_due = _due
		_due = INF
	transport.call("PUT", "%s/runs/%s" % [endpoint, record.id.uri_encode()], record.body(), SEND_TIMEOUT, _on_sent.bind(_serial))


func _on_sent(status: Variant, text: Variant, serial: int) -> void:
	if _out == 0 or serial != _out:
		return
	var sent := _out_log
	var ended := _out_ended
	var due := _out_due
	_out = 0
	_out_log = null
	var code := _status(status)
	if code == 200:
		var n := _count(text)
		if n >= 0:
			_fails = 0
			sent.acked = n
			if ended:
				sent.acked_ended = true
			if sent != current:
				_done[sent.id] = true
			# The log that is played is kept by whoever plays it, at its next rest: its file is
			# written here only when nobody else will write it. A file that is gone stays gone.
			if (sent != current or ended) and FileAccess.file_exists(_path(sent.id)):
				sent.keep()
			return
	elif code >= 400 and code < 500 and code != 429:
		# The server refuses this log: it is not sent again, and its file goes.
		_done[sent.id] = true
		if sent == current:
			_due = INF
		var path := _path(sent.id)
		if FileAccess.file_exists(path) and DirAccess.remove_absolute(path) != OK:
			push_warning("A refused log's file could not be removed: %s" % path.get_file())
		return
	_hold_until = _now + WAITS[mini(_fails, WAITS.size() - 1)]
	_fails += 1
	_not_sent(sent, due)


# The send that is out is forgotten: its answer, if one comes, is dropped.
func _give_up_out() -> void:
	var sent := _out_log
	var due := _out_due
	_out = 0
	_out_log = null
	_not_sent(sent, due)


# A log that went out and was not confirmed is to be sent again: the current one when it was
# due, a kept one when the folder is next gone through.
func _not_sent(sent: RunLog, due: float) -> void:
	if sent == current:
		_due = minf(_due, due)
	else:
		_listed = false


# The status as a whole number, 0 for anything that is not a number.
static func _status(status: Variant) -> int:
	if status is int:
		return status
	if status is float and is_finite(status):
		return int(status)
	return 0


# The count of moves in the server's answer to a log, `{"ok": true, "n": <count>}`: -1 when
# the text is not that.
static func _count(text: Variant) -> int:
	if text is not String or text.length() > MAX_ANSWER:
		return -1
	# An instance, not JSON.parse_string: a text that is not JSON must not print an error.
	var json := JSON.new()
	if json.parse(text) != OK or json.data is not Dictionary:
		return -1
	var data: Dictionary = json.data
	if data.get("ok") is not bool or not data.ok:
		return -1
	var n: Variant = data.get("n")
	if not (n is int or n is float) or not is_finite(n):
		return -1
	if n < 0 or n > 1.0e9 or n != floor(n):
		return -1
	return int(n)


static func _path(id: String) -> String:
	return RunLog.dir.path_join(id + ".json")


# Lists the kept logs' files, oldest first, without reading one.
func _list_kept() -> void:
	_listed = true
	_kept.clear()
	if not DirAccess.dir_exists_absolute(RunLog.dir):
		return
	var rows: Array = []
	for name: String in DirAccess.get_files_at(RunLog.dir):
		if not name.ends_with(".json"):
			continue
		var id := name.get_basename()
		if not _done.has(id):
			rows.append([FileAccess.get_modified_time(RunLog.dir.path_join(name)), id])
	rows.sort_custom(func(a: Array, b: Array) -> bool:
		return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])
	for row: Array in rows:
		_kept.append(row[1])


# ---------- STANDS IN FOR RunLog: a kept log read from its file ----------
# RunLog has no public way to read a kept log by its id. This one function does it with
# RunLog's public fields only, and belongs in RunLog (as a static `RunLog.kept(id)`): when it
# is there, this goes and `step` calls that.

# The kept log of this id, or null when its file is not there, is too long or is not a log.
static func _kept_log(id: String) -> RunLog:
	if id.length() != 32 or not id.is_valid_hex_number() or id.begins_with("-") or id.begins_with("+"):
		return null
	var path := _path(id)
	if not FileAccess.file_exists(path):
		return null
	var length := FileAccess.get_size(path)
	if length <= 0 or length > RunLog.FILE_CHARS:
		return null
	var bytes := FileAccess.get_file_as_bytes(path)
	# A log is plain ASCII. Anything else is left alone: reading it as text could print an error.
	var text := bytes.get_string_from_ascii()
	if bytes.is_empty() or text.length() != bytes.size() or text.to_utf8_buffer().size() != bytes.size():
		return null
	var json := JSON.new()
	if json.parse(text) != OK or json.data is not Dictionary:
		return null
	var data: Dictionary = _whole(json.data)
	if data.get("v") is not int or data.v != RunLog.VERSION:
		return null
	if data.get("id") is not String or data.id != id:
		return null
	for key: String in ["player", "version", "platform", "config", "after", "state"]:
		if data.get(key) is not String:
			return null
	if data.state != "playing" and data.state != "ended":
		return null
	if data.get("seed") is not int or data.get("secs") is not int:
		return null
	if data.get("changes") is not Dictionary or data.get("moves") is not Array:
		return null
	if data.get("base") != null and data.base is not Dictionary:
		return null
	var place: Variant = data.get("at")
	if place is not Dictionary:
		return null
	for key: String in ["n", "seed", "night", "round", "score"]:
		if place.get(key) is not int:
			return null
	for key: String in ["phase", "stance"]:
		if place.get(key) is not String:
			return null
	var record := RunLog.new()
	record.id = id
	record.player = data.player
	record.version = data.version
	record.platform = data.platform
	record.seed = data.seed
	record.config = data.config
	record.changes = data.changes
	record.base = data.get("base")
	record.after = data.after
	record.moves = data.moves
	record.at = place
	record.state = data.state
	record.ending = data.get("ending")
	record.ended_by = data.get("ended_by")
	record.secs = data.secs
	record.full = data.get("full") is bool and data.full
	record.acked = data.acked if data.get("acked") is int else -1
	record.acked_ended = data.get("acked_ended") is bool and data.acked_ended
	return record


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

# ---------- end of what stands in for RunLog ----------
