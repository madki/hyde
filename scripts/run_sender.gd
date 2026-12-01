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
## There are two channels, the question for the rule changes and the send of a log, and one
## request out on each at the most. A request not answered within its timeout and 5 seconds
## more is counted as no answer, and what comes for it later is dropped. So the transport must
## cancel what it had out on a channel when it is called again for that channel: a new call
## is the only word it gets that the one before is given up.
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
## Seconds past its timeout after which a request not answered is counted as no answer.
const GRACE := 5.0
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
# When that question is given up as not answered.
var _config_until := INF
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
# When that send is given up as not answered.
var _out_until := INF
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
	_watch(now)
	if _config_out != 0 or now < _config_next or not _can_call():
		return false
	_serial += 1
	_config_out = _serial
	_config_until = now + CONFIG_TIMEOUT + GRACE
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
	_config_until = INF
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
	# A kept log done with for this sitting may be taken up and played on: only one the
	# server refused is never sent again.
	if current == null or current.dead:
		return
	_due = minf(_due, now if at_once else now + SEND_AFTER)


## Called every frame with the time. Sends what is due, one request at a time: the current
## log first, then the kept logs the server has not confirmed whole, oldest first. A kept
## log confirmed whole is removed when its run has ended; one still playing is the kept run's
## own, so it stays, with what was confirmed written to its file.
func step(now: float) -> void:
	_now = now
	if now > _out_until or now > _config_until:
		_watch(now)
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
	var record := RunLog.kept(id)
	if record == null or record.acked == record.at.n:
		_done[id] = true
		return
	_send(record)


# A request out for longer than its timeout and the grace is counted as no answer.
func _watch(now: float) -> void:
	if _config_out != 0 and now > _config_until:
		_on_config(0, "", _config_out)
	if _out != 0 and now > _out_until:
		_on_sent(0, "", _out)


func _can_call() -> bool:
	return endpoint != "" and transport.is_valid()


func _send(record: RunLog) -> void:
	_serial += 1
	_out = _serial
	_out_log = record
	_out_ended = record.state == "ended"
	_out_due = INF
	_out_until = _now + SEND_TIMEOUT + GRACE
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
	_out_until = INF
	var code := _status(status)
	if code == 200:
		var n := _count(text)
		if n >= 0:
			_fails = 0
			sent.acked = n
			if ended:
				sent.acked_ended = true
			if sent != current:
				# The log was taken up while this send was out: its file is the current log's.
				if current != null and current.id == sent.id:
					return
				# A kept log the server has whole is done with for this sitting. One it holds at
				# another count is left as it is: writing it again would make an old file the newest.
				_done[sent.id] = true
				if n == sent.at.n:
					if ended:
						RunLog.remove(sent.id)
					elif RunLog.kept(sent.id) != null:
						# Still playing: its run may be taken up, so the file stays and says what
						# was confirmed. A file removed meanwhile is not brought back.
						sent.keep()
			elif ended:
				# The log that is played is kept by whoever plays it, at its next rest. Once it
				# has ended there is no next rest.
				sent.keep()
			return
	elif code >= 400 and code < 500 and code != 429:
		# The server refuses this log: it is not sent again, and its file goes for good.
		_done[sent.id] = true
		if sent == current:
			_due = INF
		sent.dead = true
		RunLog.remove(sent.id)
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
	_out_until = INF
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


# Lists the kept logs, oldest first, without reading one.
func _list_kept() -> void:
	_listed = true
	_kept = RunLog.kept_ids()
