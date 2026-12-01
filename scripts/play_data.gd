extends Node
## How a run went, sent to the game's server, and the rule changes asked of it. Loaded with
## the game (an autoload, `PlayData`), after Settings. Thin: it holds the two requests, the
## sender (RunSender) and the log of the run that is played (RunLog).
##
##   Rules.new_run(PlayData.changes(), seed)   # the rule changes that have arrived, {} for none
##   PlayData.began(run)                        # a new run: its log begins
##   PlayData.took_up(run)                      # a kept run is taken up: its log goes on
##   PlayData.rested(run)                       # the run is at rest: the log is kept, and sent in time
##   PlayData.ended(run)                        # the run is over: the log is sent at once
##   PlayData.title_opened()                    # the rule changes are asked for again
##
## Nothing here can stop or slow play, and nothing waits for the server. Each of those calls
## returns at once when the layer is not active, and `changes()` then gives {}. It is active
## only in an exported build that the bench does not drive: in the editor, under the bench
## (`--shot`, `--keys`, `--quit`, `--selftest`, `--run`) and in the tests there is no request
## and no file.
##
## The logs are sent only while Settings.send_play is on. Turned off, the logs kept on this
## machine and the player's id are removed; turned on in the middle of a run, a log begins
## from the run as it stands. The rule changes are asked for either way: that question
## carries the game's version and nothing else.
##
## When the window loses its focus, or the game is paused or asked to close (on the Web, a
## tab hidden or left), a log with moves the server has not confirmed is marked where the run
## stands and sent at once, once in five seconds at the most. Nothing waits for the answer
## and the log's file is not written then: the file follows the run's save, at rest. So the
## server may hold moves past the save. A run taken up from that save and played on another
## way goes on under the same log once it is as long as the one the server holds; if it comes
## to rest shorter, a new log begins from where it stands, following the old one.
##
## For a proof and for a test, `--play-data` on the command line makes the layer active in a
## build that is not exported, and under the bench too; it then prints each answer of the
## server. With `--play-data-dir=user://<folder>` beside it, the logs and the player's id are
## kept under that folder. A test sets `forced` and calls `open` with a transport of its own.

## The server's address, with no slash at its end. Empty, nothing is asked, sent or written.
const ENDPOINT := "https://dvandva-runs.sunkissed.workers.dev"
## The command-line arguments the bench drives the game with: with any of them the layer is
## not active.
const DRIVEN: Array[String] = ["shot", "keys", "quit", "selftest", "run"]
## The argument that makes the layer active all the same, and the one that names its folder.
const SEAM := "play-data"
const SEAM_DIR := "play-data-dir"
## The longest answer of the server that is read, in bytes.
const MAX_ANSWER := 8192
## The least seconds between two sends made because the player is leaving.
const LEAVE_EVERY := 5.0

# The two requests: one for the rule changes, one for the logs.
const _CONFIG := 0
const _LOGS := 1

## Set true by a test, the layer is active whatever the build: `open` is then to be called
## with the test's transport, and without one no request leaves the machine.
static var forced := false
## Where the player's id is kept: 32 hex digits, made the first time a log begins. A test
## points it elsewhere.
static var player_path := "user://player.id"

## When the rule changes are asked for and when a log is sent. Never null: while the layer is
## not active it has no address and calls nothing.
var sender := RunSender.new()

# True while the layer is active and open: every call from a screen looks at this first.
var _live := false
# Settings.send_play as it was last seen.
var _sending := false
# The log of the run that is played, and that run. The run's listener does not hold the log:
# it is kept alive here.
var _log: RunLog = null
var _log_run: RulesRun = null
# The seconds the log had when it was begun or taken up, and the time then.
var _secs_before := 0
var _since := 0.0
# The run's phase when it was last at rest, "" for a log not yet at rest in this sitting.
var _last_phase := ""
# The rule changes `changes` last gave, and their id: what the next new run's log says the
# run was made with.
var _given := {}
var _given_id := ""
# When a send was last made due because the player was leaving.
var _left_at := -INF
# How many moves the log had when it was last made due at once: those need no second word.
var _urged := -1
# The player's id, "" until a log begins.
var _player := ""
# The HTTPRequest nodes, and what each is to call with its answer.
var _wires: Array[HTTPRequest] = []
var _done: Array[Callable] = [Callable(), Callable()]
var _asked: Array[String] = ["", ""]
# True when each answer is printed.
var _trace := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	if active():
		open()


func _process(_delta: float) -> void:
	sender.step(_now())


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST:
			_leaving()


## Whether the layer may ask, send and write: the server has an address, and either the seam
## is open (`--play-data`, or `forced`) or this is an exported build the bench does not drive.
static func active() -> bool:
	if ENDPOINT.is_empty():
		return false
	if forced or Shot.has_arg(SEAM):
		return true
	if OS.has_feature("editor"):
		return false
	for name: String in DRIVEN:
		if Shot.has_arg(name):
			return false
	return true


## Opens the layer when it is active: the sender is made, the rule changes are asked for and
## the logs' folder is tidied. Called once as the game starts. `by` is a transport in place
## of the two requests (see RunSender), for a test.
func open(by: Callable = Callable()) -> void:
	close()
	if not active():
		return
	_trace = Shot.has_arg(SEAM)
	var folder := Shot.arg(SEAM_DIR)
	if _trace and folder.begins_with("user://"):
		RunLog.dir = folder.path_join("runlogs")
		player_path = folder.path_join("player.id")
	var transport := by
	if not transport.is_valid():
		# Under a test that gave no transport, nothing leaves the machine.
		transport = _no_wire if forced else _request
		if not forced:
			_make_wires()
	sender = RunSender.new(ENDPOINT, GameVersion.text(), transport)
	_sending = Settings.send_play
	sender.on = _sending
	if not Settings.changed.is_connected(_on_settings_changed):
		Settings.changed.connect(_on_settings_changed)
	_live = true
	set_process(true)
	sender.ask_config(_now())
	if _sending:
		RunLog.tidy()


## Closes the layer: nothing more is asked, sent or written until `open`. No file is removed.
func close() -> void:
	_live = false
	set_process(false)
	if Settings.changed.is_connected(_on_settings_changed):
		Settings.changed.disconnect(_on_settings_changed)
	for wire: HTTPRequest in _wires:
		if is_instance_valid(wire):
			wire.cancel_request()
			wire.queue_free()
	_wires.clear()
	_done = [Callable(), Callable()]
	_let_go()
	sender = RunSender.new()
	_given = {}
	_given_id = ""
	_player = ""


# ---------- the calls from the screens ----------

## The rule changes that have arrived, as Rules.new_run takes them: {} for none, and when the
## layer is not active.
func changes() -> Dictionary:
	if not _live:
		return {}
	_given_id = sender.config_id()
	_given = sender.changes()
	return _given.duplicate(true)


## A new run has been made, with what `changes` just gave: its log begins.
func began(run: RulesRun) -> void:
	if not _live or not _sending or run == null:
		return
	_hold(RunLog.begin(run, _player_id(), GameVersion.text(), _given_id, _given), run)
	# No run before this one can be taken up now: their logs go, but for one not yet sent.
	RunLog.tidy(_log.id, true)


## A run kept on this machine has been taken up: its log goes on, with the player it was
## begun with, or a new one begins from the run as it stands.
func took_up(run: RulesRun) -> void:
	if not _live or not _sending or run == null:
		return
	var record := RunLog.take_up(run, "", GameVersion.text())
	if record == null:
		return
	if record.player == "":
		record.player = _player_id()
	_hold(record, run)


## The run is at rest (beside RunSave.keep): the log is marked and kept, and sent within 20
## seconds, or at once when the run's phase is not the one it last rested in.
func rested(run: RulesRun) -> void:
	if not _live or not _sending or run == null:
		return
	if _log == null or run != _log_run:
		# A run with no log yet: one begins from where it stands.
		took_up(run)
		if _log == null:
			return
	_follow_if_behind(run)
	_log.mark(run, _seconds())
	_log.keep()
	if run.phase != _last_phase:
		_urged = _log.moves.size()
	sender.note(_now(), run.phase != _last_phase)
	_last_phase = run.phase


## The run is over: the log is marked, kept and sent at once. Said twice, the second is
## nothing.
func ended(run: RulesRun) -> void:
	if not _live or not _sending or run == null or _log == null or run != _log_run:
		return
	if _log.state == "ended":
		return
	_follow_if_behind(run)
	_log.mark(run, _seconds())
	_log.keep()
	sender.note(_now(), true)


## The title has opened: the rule changes are asked for, when they were not within the last
## minute.
func title_opened() -> void:
	if _live:
		sender.ask_config(_now())


# ---------- the log that is played ----------

func _hold(record: RunLog, run: RulesRun) -> void:
	_log = record
	_log_run = run
	_secs_before = record.secs
	_since = _now()
	_last_phase = ""
	_urged = -1
	sender.current = record


# The player may be leaving: a log with moves the server has not confirmed is marked where
# the run stands and sent at once. No file is written, and nothing waits. A run that has just
# ended is left to `ended`, which follows its save being cleared.
func _leaving() -> void:
	if not _live or not _sending or _log == null or _log_run == null or _log.dead:
		return
	# A log with no move yet is sent at its first rest, and that is soon enough.
	if _log_run.ending != null or maxi(maxi(_log.acked, _urged), 0) >= _log.moves.size():
		return
	var now := _now()
	if now - _left_at < LEAVE_EVERY:
		return
	_left_at = now
	_urged = _log.moves.size()
	_log.mark(_log_run, _seconds())
	sender.note(now, true)
	sender.step(now)


# The server holds more moves of this log than the run has made: moves sent as the player
# left, past the save the run was taken up from, and the run has gone another way since. The
# server would not take this log until it is as long, so a new one begins from the run as
# it stands, following the old one, with the same player.
func _follow_if_behind(run: RulesRun) -> void:
	if _log.acked <= _log.moves.size():
		return
	var old := _log
	var seconds := _seconds()
	# The old log's file goes first: it may stand where the run stands, and would be gone on with.
	RunLog.remove(old.id)
	var record := RunLog.take_up(run, "", GameVersion.text())
	if record == null:
		return
	if record.base != null and record.moves.is_empty():
		record.player = old.player
		record.after = old.id
		record.config = old.config
		record.changes = old.changes.duplicate(true)
		record.secs = seconds
	_hold(record, run)


# The log that is played is let go of, and its run is heard no more. Its file stays.
func _let_go() -> void:
	if _log_run != null:
		_log_run.heard = Callable()
	_log = null
	_log_run = null
	_last_phase = ""
	sender.current = null


# Sending was turned off or on.
func _on_settings_changed() -> void:
	if not _live or Settings.send_play == _sending:
		return
	_sending = Settings.send_play
	sender.on = _sending
	if _sending:
		# In the middle of a run: a log begins from the run as it stands.
		var run: RulesRun = SceneFlow.run
		if run != null and run.ending == null:
			took_up(run)
		return
	# Off: what was on its way is called back, and nothing of the player's runs stays here.
	if _wires.size() > _LOGS and is_instance_valid(_wires[_LOGS]):
		_wires[_LOGS].cancel_request()
	_done[_LOGS] = Callable()
	_let_go()
	RunLog.forget_all()
	if FileAccess.file_exists(player_path):
		DirAccess.remove_absolute(player_path)
	_player = ""


# Seconds the run of the log has been on the table, all sittings.
func _seconds() -> int:
	return _secs_before + int(maxf(_now() - _since, 0.0))


# Seconds since the game started.
static func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


# ---------- the player's id ----------

# The player's id: the one kept at `player_path`, or a new one, written there. One that
# cannot be written holds for this sitting.
func _player_id() -> String:
	if _player != "":
		return _player
	var text := ""
	var file := FileAccess.open(player_path, FileAccess.READ) if FileAccess.file_exists(player_path) else null
	if file != null:
		text = file.get_buffer(32).get_string_from_ascii()
		file.close()
	if not _is_id(text):
		text = _new_id()
		var folder := player_path.get_base_dir()
		if not DirAccess.dir_exists_absolute(folder):
			DirAccess.make_dir_recursive_absolute(folder)
		file = FileAccess.open(player_path, FileAccess.WRITE)
		if file != null:
			file.store_string(text)
			file.close()
	_player = text
	return text


# 16 random bytes as hex.
static func _new_id() -> String:
	var bytes := Crypto.new().generate_random_bytes(16)
	if bytes.size() == 16:
		return bytes.hex_encode()
	var text := ""
	for i in 4:
		text += "%08x" % randi()
	return text


# Whether the text is 32 hex digits, in lower case.
static func _is_id(text: String) -> bool:
	if text.length() != 32:
		return false
	for i in 32:
		if not "0123456789abcdef".contains(text[i]):
			return false
	return true


# ---------- the requests ----------

# The two HTTPRequest nodes. No thread, and no header but the one a log's body needs: the
# Web's requests go through the browser, which sets the rest itself.
func _make_wires() -> void:
	for slot in 2:
		var wire := HTTPRequest.new()
		wire.use_threads = false
		wire.accept_gzip = false
		wire.body_size_limit = MAX_ANSWER
		wire.request_completed.connect(_on_answer.bind(slot))
		add_child(wire)
		_wires.append(wire)


# The sender's transport. It always answers, with status 0 when the request could not be
# started, and a request still out on the same channel is cancelled first.
func _request(method: String, url: String, body: String, timeout: float, done: Callable) -> void:
	var slot := _LOGS if method == "PUT" else _CONFIG
	_asked[slot] = "%s %s" % [method, url.trim_prefix(ENDPOINT)]
	_done[slot] = Callable()
	if slot >= _wires.size() or not is_instance_valid(_wires[slot]):
		_answer.call_deferred(slot, done, 0, "")
		return
	var wire := _wires[slot]
	wire.cancel_request()
	wire.timeout = maxf(timeout, 1.0)
	var error: Error
	if method == "PUT":
		error = wire.request(url, PackedStringArray(["content-type: application/json"]), HTTPClient.METHOD_PUT, body)
	else:
		error = wire.request(url)
	if error != OK:
		_answer.call_deferred(slot, done, 0, "")
		return
	_done[slot] = done


# The transport of a test that gave none: no request is made, and the answer is none.
func _no_wire(_method: String, _url: String, _body: String, _timeout: float, done: Callable) -> void:
	_answer.call_deferred(-1, done, 0, "")


func _on_answer(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray, slot: int) -> void:
	var done := _done[slot]
	_done[slot] = Callable()
	var text := body.get_string_from_utf8() if body.size() <= MAX_ANSWER else ""
	_answer(slot, done, code if result == HTTPRequest.RESULT_SUCCESS else 0, text)


# Gives an answer to whoever asked, if it is still there to hear it.
func _answer(slot: int, done: Callable, status: int, text: String) -> void:
	if _trace and slot >= 0:
		print("PlayData %.1fs: %s -> %d %s" % [_now(), _asked[slot], status, text.left(200)])
	if done.is_valid():
		done.call(status, text)
