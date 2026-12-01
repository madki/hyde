extends "res://tests/case.gd"
## When the rule changes are asked for and a log is sent (RunSender), under a clock and a
## transport of the test's own: the waits to the second, one request out at a time, what each
## answer does to the log and its file, and that no answer, however wrong, is an error.

const PLAYER := "0123456789abcdef0123456789abcdef"
const VERSION := "1.0.0+test"
const SERVER := "https://example.invalid"
const GOOD := "{\"ok\": true, \"n\": %d}"


# The test's transport: it keeps each call and answers when told.
class Wire:
	var calls: Array = []
	var answered := 0
	# The test's time, and how often a log was sent while the one before was neither answered
	# nor out for longer than its timeout and 5 seconds.
	var now := 0.0
	var overlaps := 0

	func send(method: String, url: String, body: String, timeout: float, done: Callable) -> void:
		for c: Dictionary in calls:
			if c.method == method and not c.answered and now - c.at <= c.timeout + 5.0:
				overlaps += 1
		calls.append({"method": method, "url": url, "body": body, "timeout": timeout, "done": done, "at": now, "answered": false})

	# Answers a call: the last one when none is named.
	func answer(status: Variant, text: Variant = "", index: int = -1) -> void:
		answered += 1
		calls[index].answered = true
		calls[index].done.call(status, text)

	func count(method: String = "") -> int:
		var n := 0
		for c: Dictionary in calls:
			if method == "" or c.method == method:
				n += 1
		return n


# Runs `body` with RunLog.dir pointed at a folder of its own, removed afterwards.
func _with_test_dir(body: Callable) -> void:
	var kept := RunLog.dir
	var root := "user://test_run_sender_%d" % Time.get_ticks_usec()
	RunLog.dir = root.path_join("logs")
	body.call()
	_clear(root)
	RunLog.dir = kept


func _clear(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for name: String in DirAccess.get_directories_at(path):
		_clear(path.path_join(name))
	for name: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(name))
	DirAccess.remove_absolute(path)


func _sender(wire: Wire) -> RunSender:
	return RunSender.new(SERVER, VERSION, wire.send)


# A log of a new run with this many moves heard, marked, and kept unless told not to.
func _log(seed_value: int, moves: int = 0, kept: bool = true) -> RunLog:
	var run := Rules.new_run({}, seed_value)
	var record := RunLog.begin(run, PLAYER, VERSION)
	for i in moves:
		record.hear(["drink"])
	record.mark(run, 60)
	if kept:
		record.keep()
	return record


func _path(record: RunLog) -> String:
	return RunLog.dir.path_join(record.id + ".json")


func _has_file(record: RunLog) -> bool:
	return FileAccess.file_exists(_path(record))


func _file_of(record: RunLog) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(_path(record)))


func _write(name: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(RunLog.dir)
	var file := FileAccess.open(RunLog.dir.path_join(name), FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _config(id: String, changes: Dictionary = {}, send: bool = true) -> String:
	return JSON.stringify({"id": id, "changes": changes, "send": send})


# ---------- the rule changes ----------

func test_config_is_asked_once_a_minute_and_never_twice_at_once() -> void:
	var wire := Wire.new()
	var s := _sender(wire)
	eq(s.changes(), {}, "no changes before an answer")
	eq(s.config_id(), "", "no id before an answer")
	ok(s.ask_config(0.0), "the first question is made")
	eq(wire.calls.size(), 1, "one call")
	var call: Dictionary = wire.calls[0]
	eq([call.method, call.url, call.body, call.timeout], ["GET", SERVER + "/config?v=1.0.0%2Btest", "", 4.0], "a GET of the config with the version, 4 seconds")
	ok(not s.ask_config(5.0), "not again while one is out")
	wire.answer(200, _config("a1", {"target_scale": 0.9, "salt_start": 3}))
	eq(s.config_id(), "a1", "the id of the answer")
	eq(s.changes(), {"target_scale": 0.9, "salt_start": 3}, "the changes of the answer")
	ok(not s.ask_config(59.99), "not within 60 seconds of the last question")
	ok(s.ask_config(60.0), "again at 60 seconds")
	ok(not s.ask_config(69.0), "and not while that one is out")
	eq(wire.calls.size(), 2, "two calls in all")
	wire.answer(200, _config("", {}))
	eq([s.config_id(), s.changes()], ["", {}], "an answer of no changes is a good answer")
	var given := s.changes()
	given["x"] = 1
	eq(s.changes(), {}, "the changes given out are a copy")


func test_config_asked_at_sixty_seconds_from_the_question_not_the_answer() -> void:
	var wire := Wire.new()
	var s := _sender(wire)
	s.ask_config(10.0)
	wire.answer(0)
	ok(not s.ask_config(69.99), "not at 59.99 seconds")
	ok(s.ask_config(70.0), "at 60 seconds, after no answer")


func test_config_a_bad_answer_leaves_the_last_good_one() -> void:
	var wire := Wire.new()
	var s := _sender(wire)
	s.ask_config(0.0)
	wire.answer(200, _config("good", {"salt_price": 2}))
	var bad := [
		[0, ""],
		[500, _config("x", {})],
		[404, "not found"],
		[200, ""],
		[200, "<html>rubbish"],
		[200, "x".repeat(1000000)],
		[200, _config("x", {"no_such_rule": 1})],
		[200, _config("x", {"salt_price": 99})],
		[200, "[1, 2]"],
		["200", _config("x", {})],
		[null, null],
		[200, 12],
	]
	var now := 0.0
	for answer: Array in bad:
		now += 60.0
		ok(s.ask_config(now), "asked again after a bad answer")
		wire.answer(answer[0], answer[1])
		eq([s.config_id(), s.changes()], ["good", {"salt_price": 2}], "the last good answer stands after %s" % str(answer[0]))
	ok(not s.stopped(), "none of them stops the logs")


func test_config_a_late_answer_after_a_newer_one_is_dropped() -> void:
	var wire := Wire.new()
	var s := _sender(wire)
	s.ask_config(0.0)
	wire.answer(0, "", 0)
	s.ask_config(60.0)
	wire.answer(200, _config("new", {"salt_rise": 1}), 1)
	wire.answer(200, _config("old", {"salt_rise": 2}, false), 0)
	eq([s.config_id(), s.changes()], ["new", {"salt_rise": 1}], "the newer answer stands")
	ok(not s.stopped(), "and the late one's send: false is not heard")
	wire.answer(200, _config("twice", {}), 1)
	eq(s.config_id(), "new", "an answer that comes twice is dropped the second time")
	# The late answer of a question still out, when an older one answers: only its own counts.
	s.ask_config(120.0)
	wire.answer(200, _config("old", {}), 0)
	eq(s.config_id(), "new", "an old answer does not stand in for the one that is out")
	ok(not s.ask_config(125.0), "and the one that is out is still out")
	wire.answer(200, _config("third", {}), 2)
	eq(s.config_id(), "third", "its own answer is taken")


func test_a_question_never_answered_is_given_up_and_its_late_answer_dropped() -> void:
	var wire := Wire.new()
	var s := _sender(wire)
	s.ask_config(0.0)
	for t in 60:
		s.step(float(t))
	ok(s.ask_config(60.0), "asked again at 60 seconds though the first was never answered")
	wire.answer(200, _config("late", {"salt_rise": 1}, false), 0)
	eq([s.config_id(), s.stopped()], ["", false], "the first one's answer, when it comes, is dropped")
	wire.answer(200, _config("new", {}), 1)
	eq(s.config_id(), "new", "the second one's is taken")
	# Given up after its timeout and 5 seconds, not before.
	s.ask_config(120.0)
	s.step(129.0)
	wire.answer(200, _config("in time", {}), 2)
	eq(s.config_id(), "in time", "an answer at 9 seconds is taken")
	s.ask_config(180.0)
	s.step(189.5)
	wire.answer(200, _config("too late", {}), 3)
	eq(s.config_id(), "in time", "one after 9 seconds is not")


func test_send_false_stops_sends_and_not_asks() -> void:
	_with_test_dir(func() -> void:
		var wire := Wire.new()
		var s := _sender(wire)
		_log(3, 2)
		s.current = _log(4, 1)
		s.ask_config(0.0)
		wire.answer(200, _config("stop", {"salt_rise": 1}, false))
		ok(s.stopped(), "the flag is set")
		eq(s.changes(), {"salt_rise": 1}, "its changes are taken all the same")
		s.note(1.0, true)
		for t in 400:
			s.step(1.0 + t)
		eq(wire.count("PUT"), 0, "no log is sent, the current one or a kept one")
		ok(s.ask_config(60.0), "the rule changes are still asked for")
		wire.answer(200, _config("go", {}, true))
		ok(s.stopped(), "and a later send: true does not start the logs again in this sitting")
		s.step(500.0)
		eq(wire.count("PUT"), 0, "still none"))


func test_send_false_in_a_refused_answer_is_not_heard() -> void:
	var wire := Wire.new()
	var s := _sender(wire)
	s.ask_config(0.0)
	wire.answer(200, _config("x", {"no_such_rule": 1}, false))
	ok(not s.stopped(), "only a good answer stops the logs")


func test_no_endpoint_or_no_transport_calls_nothing() -> void:
	_with_test_dir(func() -> void:
		var wire := Wire.new()
		var s := RunSender.new("", VERSION, wire.send)
		_log(5, 2)
		s.current = _log(6, 1)
		ok(not s.ask_config(0.0), "no question without an endpoint")
		s.note(0.0, true)
		for t in 100:
			s.step(float(t))
		eq(wire.calls.size(), 0, "the transport is never called")
		var bare := RunSender.new(SERVER, VERSION)
		bare.current = s.current
		ok(not bare.ask_config(0.0), "no question without a transport")
		bare.note(0.0, true)
		bare.step(1.0)
		ok(true, "and a step without a transport is quiet"))


# ---------- when a log is sent ----------

func test_a_log_is_sent_twenty_seconds_after_the_first_change() -> void:
	_with_test_dir(func() -> void:
		var wire := Wire.new()
		var s := _sender(wire)
		var record := _log(7, 3)
		s.current = record
		for t in 100:
			s.step(float(t))
		eq(wire.calls.size(), 0, "nothing is sent for a log that has not changed")
		s.note(105.0)
		s.note(110.0)
		s.note(124.0)
		s.step(124.99)
		eq(wire.calls.size(), 0, "not at 19.99 seconds")
		s.step(125.0)
		eq(wire.calls.size(), 1, "at 20 seconds after the first change, later ones do not put it off")
		var call: Dictionary = wire.calls[0]
		eq([call.method, call.url, call.timeout], ["PUT", SERVER + "/runs/" + record.id, 8.0], "a PUT of the run, 8 seconds")
		eq(call.body, record.body(), "the body is the log's")
		ok(not call.body.contains("acked"), "without what is kept beside it")
		wire.answer(200, GOOD % 3)
		eq(record.acked, 3, "acked is the server's count")
		ok(not record.acked_ended, "not ended")
		for t in 400:
			s.step(125.0 + t)
		eq(wire.calls.size(), 1, "and nothing more is sent until it changes")
		# A change while a send is out waits its own 20 seconds.
		s.note(600.0, true)
		s.step(600.0)
		eq(wire.calls.size(), 2, "at once when asked")
		s.note(603.0)
		wire.answer(200, GOOD % 3)
		s.step(622.99)
		eq(wire.calls.size(), 2, "the change made while it was out is not sent before its time")
		s.step(623.0)
		eq(wire.calls.size(), 3, "and is sent at its 20 seconds")
		wire.answer(200, GOOD % 3)
		# At once overtakes a wait already running.
		s.note(700.0)
		s.note(701.0, true)
		s.step(701.0)
		eq(wire.calls.size(), 4, "at once overtakes the 20 seconds"))


func test_never_two_requests_out() -> void:
	_with_test_dir(func() -> void:
		var wire := Wire.new()
		var s := _sender(wire)
		_log(8, 1)
		_log(9, 2)
		s.current = _log(10, 1)
		var now := 0.0
		var statuses := [200, 500, 0, 200, 429, 200, 200, 503, 200, 200]
		for round_no in statuses.size():
			# Answered quickly, then left without an answer for a long while.
			for i in 700:
				now += 1.0
				wire.now = now
				if i % 7 == 0:
					s.note(now, i % 2 == 0)
				s.step(now)
				if i < 350 and i % 5 == 0 and wire.count("PUT") > 0 and not wire.calls[-1].answered:
					wire.answer(statuses[(round_no + i) % statuses.size()], GOOD % 1)
		eq(wire.overlaps, 0, "no send is made while the sender still waits for another")
		ok(wire.count("PUT") >= 20, "and sends were made (%d)" % wire.count("PUT")))


func test_a_send_never_answered_goes_on_by_the_waits() -> void:
	_with_test_dir(func() -> void:
		var wire := Wire.new()
		var s := _sender(wire)
		var record := _log(30, 2)
		s.current = record
		s.note(0.0, true)
		s.step(0.0)
		eq(wire.calls.size(), 1, "sent")
		# Given up at 13 seconds; then the waits, each from when the one before was given up.
		var gone_at := 0.0
		var sent_at := 0.0
		for wait: float in [30.0, 60.0, 120.0, 300.0, 300.0]:
			var sent := wire.calls.size()
			s.step(sent_at + 13.0)
			gone_at = sent_at + 13.5
			s.step(gone_at)
			s.step(gone_at + wait - 0.5)
			eq(wire.calls.size(), sent, "not before %d seconds after it was given up" % wait)
			sent_at = gone_at + wait
			s.step(sent_at)
			eq(wire.calls.size(), sent + 1, "again at %d seconds" % wait)
			eq(wire.calls[-1].url, SERVER + "/runs/" + record.id, "the same log")
		# A late answer for a send that was given up changes nothing.
		var before := FileAccess.get_file_as_string(_path(record))
		wire.answer(200, GOOD % 2, 0)
		eq(record.acked, -1, "a late good answer confirms nothing")
		wire.answer(400, "", 1)
		ok(_has_file(record) and not record.dead, "a late refusal removes nothing")
		eq(FileAccess.get_file_as_string(_path(record)), before, "and the file is as it was")
		wire.answer(500, "", 2)
		s.step(sent_at + 1.0)
		eq(wire.calls.size(), 6, "nor does a late failure set a wait or a send")
		wire.answer(200, GOOD % 2)
		eq(record.acked, 2, "the answer of the send that is out is taken")
		# An answer just inside the 13 seconds is taken.
		s.note(sent_at + 2.0, true)
		s.step(sent_at + 2.0)
		s.step(sent_at + 15.0)
		wire.answer(200, GOOD % 5)
		eq(record.acked, 5, "an answer at 13 seconds is in time")
		# A kept log never answered is given up and sent again the same way.
		RunLog.remove(record.id)
		var kept := _log(31, 1)
		s.current = null
		var t0 := sent_at + 100.0
		s.step(t0)
		s.step(t0 + 1.0)
		eq(wire.calls[-1].url, SERVER + "/runs/" + kept.id, "a kept log is sent")
		var sent := wire.calls.size()
		s.step(t0 + 14.5)
		for t in 30:
			s.step(t0 + 14.5 + t)
		eq(wire.calls.size(), sent, "given up, it waits 30 seconds")
		for t in 5:
			s.step(t0 + 44.5 + t)
		eq(wire.calls.size(), sent + 1, "and is sent again")
		eq(wire.calls[-1].url, SERVER + "/runs/" + kept.id, "the same kept log"))


func test_a_good_answer_is_written_for_an_ended_log_and_a_kept_one() -> void:
	_with_test_dir(func() -> void:
		var wire := Wire.new()
		var s := _sender(wire)
		var record := _log(11, 4)
		s.current = record
		s.note(0.0, true)
		s.step(0.0)
		wire.answer(200, GOOD % 4)
		eq(record.acked, 4, "acked in the log")
		ok(_has_file(record), "the file is kept")
		record.state = "ended"
		record.keep()
		s.note(1.0, true)
		s.step(1.0)
		ok(wire.calls[-1].body.contains("\"state\":\"ended\""), "sent as ended")
		wire.answer(200, GOOD % 4)
		ok(record.acked_ended, "acked_ended once it was sent ended")
		eq([_file_of(record).acked, _file_of(record).acked_ended], [4.0, true], "and the file says so"))


func test_a_refused_log_loses_its_file_and_is_not_sent_again() -> void:
	_with_test_dir(func() -> void:
		for status: int in [400, 404, 413, 422, 499]:
			var wire := Wire.new()
			var s := _sender(wire)
			var record := _log(12, 2)
			s.current = record
			s.note(0.0, true)
			s.step(0.0)
			wire.answer(status, "no")
			ok(not _has_file(record), "%d removes the file" % status)
			eq(record.acked, -1, "%d confirms nothing" % status)
			s.note(1.0, true)
			for t in 1000:
				s.step(1.0 + t)
			eq(wire.calls.size(), 1, "%d is not tried again" % status)
			ok(record.dead, "%d: the log is dead" % status)
			var moves := record.moves.size()
			record.hear(["drink"])
			record.mark(Rules.new_run({}, 12), 99)
			record.keep()
			ok(not _has_file(record), "%d: kept again, it has no file" % status)
			eq([record.moves.size(), record.secs], [moves, 60], "%d: and it hears and marks nothing" % status)
			# The next sitting: a new sender over the same folder.
			var next_wire := Wire.new()
			var next := _sender(next_wire)
			for t in 50:
				next.step(float(t))
			eq(next_wire.calls.size(), 0, "%d: the next sitting sends nothing for it" % status)
		# A kept log that is refused goes the same way, and the next one follows at once.
		var wire := Wire.new()
		var s := _sender(wire)
		var first := _log(13, 1)
		OS.delay_msec(1100)
		var second := _log(14, 1)
		for t in 5:
			s.step(float(t))
		eq(wire.calls[0].url, SERVER + "/runs/" + first.id, "the older kept log goes first")
		wire.answer(400, "")
		ok(not _has_file(first), "its file is removed")
		for t in 5:
			s.step(5.0 + t)
		eq(wire.calls.size(), 2, "the next goes without a wait")
		eq(wire.calls[1].url, SERVER + "/runs/" + second.id, "and it is the other log"))


func test_a_failed_send_is_tried_again_by_the_waits() -> void:
	_with_test_dir(func() -> void:
		var wire := Wire.new()
		var s := _sender(wire)
		var record := _log(15, 2)
		s.current = record
		s.note(0.0, true)
		s.step(0.0)
		var now := 0.0
		var answers := [[500, "down"], [0, ""], [429, "slow"], [502, ""], [200, "rubbish"], [301, ""]]
		var waits := [30.0, 60.0, 120.0, 300.0, 300.0, 300.0]
		for i in answers.size():
			var sent := wire.calls.size()
			now += 3.0
			s.step(now)
			wire.answer(answers[i][0], answers[i][1])
			eq(record.acked, -1, "%s confirms nothing" % str(answers[i][0]))
			ok(_has_file(record), "%s leaves the file" % str(answers[i][0]))
			s.note(now + 1.0, true)
			s.step(now + waits[i] - 0.01)
			eq(wire.calls.size(), sent, "not before %d seconds after %s" % [waits[i], str(answers[i][0])])
			now += waits[i]
			s.step(now)
			eq(wire.calls.size(), sent + 1, "again at %d seconds after %s" % [waits[i], str(answers[i][0])])
			eq(wire.calls[-1].url, SERVER + "/runs/" + record.id, "the same log")
		wire.answer(200, GOOD % 2)
		eq(record.acked, 2, "a good answer confirms it")
		# The wait is back to the first.
		s.note(now, true)
		s.step(now)
		var sent := wire.calls.size()
		wire.answer(500, "")
		s.step(now + 29.99)
		eq(wire.calls.size(), sent, "after a good answer the wait is 30 seconds again: not before")
		s.step(now + 30.0)
		eq(wire.calls.size(), sent + 1, "and at 30 seconds"))


func test_off_sends_nothing_and_an_answer_after_it_changes_nothing() -> void:
	_with_test_dir(func() -> void:
		var wire := Wire.new()
		var s := _sender(wire)
		_log(16, 1)
		var record := _log(17, 2)
		record.state = "ended"
		record.keep()
		s.current = record
		s.on = false
		s.note(0.0, true)
		for t in 400:
			s.step(float(t))
		eq(wire.count("PUT"), 0, "nothing is sent while off")
		ok(s.ask_config(400.0), "the rule changes are asked for all the same")
		wire.answer(200, _config("c", {"salt_rise": 2}))
		eq(s.config_id(), "c", "and their answer is taken")
		s.on = true
		s.step(401.0)
		eq(wire.count("PUT"), 1, "on again, what was due is sent")
		var before := FileAccess.get_file_as_string(_path(record))
		s.on = false
		wire.answer(200, GOOD % 2)
		eq([record.acked, record.acked_ended], [-1, false], "an answer after off confirms nothing")
		eq(FileAccess.get_file_as_string(_path(record)), before, "and the file is as it was")
		wire.answer(400, "")
		ok(_has_file(record), "a refusal after off removes nothing")
		for t in 400:
			s.step(402.0 + t)
		eq(wire.count("PUT"), 1, "and nothing follows")
		s.on = true
		s.step(900.0)
		eq(wire.count("PUT"), 2, "on again, the log not confirmed is sent again")
		eq(wire.calls[-1].url, SERVER + "/runs/" + record.id, "the same log")
		wire.answer(200, GOOD % 2, 1)
		eq([record.acked, record.acked_ended], [-1, false], "the dropped send's answer is still dropped")
		wire.answer(200, GOOD % 2)
		eq([record.acked, record.acked_ended], [2, true], "and the new one's is taken"))


# ---------- the kept logs ----------

func test_kept_logs_not_confirmed_are_sent_oldest_first_one_at_a_time() -> void:
	_with_test_dir(func() -> void:
		var wire := Wire.new()
		var s := _sender(wire)
		var oldest := _log(18, 2)
		oldest.acked = 1
		oldest.keep()
		var whole := _log(19, 3)
		whole.acked = 3
		whole.keep()
		_write("notes.txt", "not a log")
		_write("ffffffffffffffffffffffffffffffff.json", "{\"v\": 1, rubbish")
		_write("eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee.json", "[]")
		_write("dddddddddddddddddddddddddddddddd.json", "{\"v\": 1, \"id\": 7, \"at\": \"x\"}")
		_write("short.json", "{}")
		OS.delay_msec(1100)
		var newer := _log(20, 1)
		newer.state = "ended"
		newer.keep()
		var current := _log(21, 1)
		s.current = current
		s.note(0.0, true)
		s.step(0.0)
		eq(wire.calls[0].url, SERVER + "/runs/" + current.id, "the current log goes before the kept ones")
		for t in 10:
			s.step(float(t))
		eq(wire.calls.size(), 1, "and no kept log goes while it is out")
		wire.answer(200, GOOD % 1)
		for t in 10:
			s.step(30.0 + t)
		eq(wire.calls.size(), 2, "then one kept log")
		eq(wire.calls[1].url, SERVER + "/runs/" + oldest.id, "the oldest not confirmed")
		eq(JSON.parse_string(wire.calls[1].body), JSON.parse_string(oldest.body()), "its body is the log's")
		eq(wire.calls[1].body, oldest.body(), "to the letter")
		wire.answer(200, GOOD % 2)
		ok(_has_file(oldest), "confirmed whole and still playing, its file stays")
		eq(_file_of(oldest).acked, 2.0, "and says what was confirmed")
		for t in 10:
			s.step(60.0 + t)
		eq(wire.calls.size(), 3, "then the next")
		eq(wire.calls[2].url, SERVER + "/runs/" + newer.id, "the newer one")
		wire.answer(200, GOOD % 1)
		ok(not _has_file(newer), "an ended one confirmed whole is removed")
		ok(_has_file(whole) and _has_file(current), "the others' files are not touched")
		for t in 1000:
			s.step(90.0 + t)
		eq(wire.calls.size(), 3, "the confirmed log, the current one's file and the files that are not logs are never sent")
		# A log the server holds at another count is sent once a sitting, not over and over.
		var odd := _log(22, 5)
		s.current = _log(23, 1)
		var odd_text := FileAccess.get_file_as_string(_path(odd))
		for t in 10:
			s.step(2000.0 + t)
		var urls: Array = []
		for i in range(3, wire.calls.size()):
			urls.append(wire.calls[i].url)
		ok(urls.has(SERVER + "/runs/" + odd.id) or urls.has(SERVER + "/runs/" + current.id), "a new current log has the folder looked at again")
		for i in 6:
			if wire.count("PUT") > wire.answered:
				wire.answer(200, GOOD % 9)
			for t in 10:
				s.step(2010.0 + i * 10 + t)
		eq(wire.calls.size(), 5, "each of the two is sent once, though the server's count is not the log's")
		eq(FileAccess.get_file_as_string(_path(odd)), odd_text, "and its file is left as it was"))


func test_a_failed_kept_log_waits_and_is_sent_again() -> void:
	_with_test_dir(func() -> void:
		var wire := Wire.new()
		var s := _sender(wire)
		var record := _log(24, 2)
		for t in 5:
			s.step(float(t))
		eq(wire.calls.size(), 1, "the kept log is sent")
		s.step(10.0)
		wire.answer(0)
		for t in 30:
			s.step(10.0 + t)
		eq(wire.calls.size(), 1, "not within 30 seconds of the failure")
		for t in 5:
			s.step(40.0 + t)
		eq(wire.calls.size(), 2, "again after 30 seconds")
		eq(wire.calls[1].url, SERVER + "/runs/" + record.id, "the same log")
		wire.answer(200, GOOD % 2)
		eq(_file_of(record).acked, 2.0, "and, confirmed whole, kept with what was confirmed")
		for t in 100:
			s.step(50.0 + t)
		eq(wire.calls.size(), 2, "and not sent again"))


func test_the_folder_is_not_gone_through_on_every_step() -> void:
	_with_test_dir(func() -> void:
		var wire := Wire.new()
		var s := _sender(wire)
		for t in 10:
			s.step(float(t))
		eq(wire.calls.size(), 0, "nothing to send")
		# A log that turns up after the folder was looked at is not seen: no step looks again.
		_log(25, 2)
		var started := Time.get_ticks_msec()
		for t in 200000:
			s.step(10.0 + t * 0.016)
		var took := Time.get_ticks_msec() - started
		eq(wire.calls.size(), 0, "idle steps do not list or read the folder")
		ok(took < 2000, "200000 idle steps are quick (%d ms)" % took))


# ---------- answers that are wrong ----------

func test_no_answer_however_wrong_is_an_error() -> void:
	_with_test_dir(func() -> void:
		var answers := [
			[200, ""],
			[200, "{"],
			[200, "x".repeat(1000000)],
			[200, "{\"ok\": false, \"n\": 2}"],
			[200, "{\"ok\": true}"],
			[200, "{\"ok\": true, \"n\": -1}"],
			[200, "{\"ok\": true, \"n\": 1.5}"],
			[200, "{\"ok\": true, \"n\": \"2\"}"],
			[200, "{\"ok\": 1, \"n\": 2}"],
			[200, "[true]"],
			[200, null],
			[200, 7],
			[204, ""],
			[-1, ""],
			[99999, "x"],
			["200", GOOD % 2],
			[null, null],
			[NAN, ""],
		]
		for answer: Array in answers:
			var wire := Wire.new()
			var s := _sender(wire)
			var record := _log(26, 2)
			s.current = record
			s.note(0.0, true)
			s.step(0.0)
			wire.answer(answer[0], answer[1])
			eq(record.acked, -1, "%s with %s confirms nothing" % [str(answer[0]), str(answer[1]).left(20)])
			ok(_has_file(record), "and leaves the file")
			s.step(29.0)
			eq(wire.calls.size(), 1, "and is waited on")
			s.step(30.0)
			eq(wire.calls.size(), 2, "and tried again")
		# An answer that comes twice: the second is dropped.
		var wire := Wire.new()
		var s := _sender(wire)
		var record := _log(27, 2)
		s.current = record
		s.note(0.0, true)
		s.step(0.0)
		wire.answer(200, GOOD % 2)
		wire.answer(200, GOOD % 7)
		wire.answer(400, "")
		wire.answer(500, "")
		eq(record.acked, 2, "the first answer stands")
		ok(_has_file(record), "the second cannot remove the file")
		s.note(1.0, true)
		s.step(1.0)
		eq(wire.calls.size(), 2, "nor set a wait")
		# An answer for a log that is gone: its file removed and another log on the table.
		DirAccess.remove_absolute(_path(record))
		s.current = null
		wire.answer(200, GOOD % 2)
		ok(not _has_file(record), "a good answer does not bring a removed file back")
		s.note(2.0, true)
		s.step(2.0)
		var gone := _log(28, 1)
		s.current = gone
		s.note(3.0, true)
		s.step(3.0)
		DirAccess.remove_absolute(_path(gone))
		s.current = _log(29, 1)
		wire.answer(404, "")
		wire.answer(0, "", -1)
		ok(true, "a refusal for a log whose file is gone is quiet")
		RunLog.forget_all()
		for t in 100:
			s.step(4.0 + t)
		ok(true, "and steps over an emptied folder are quiet"))


func test_a_kept_log_confirmed_whole_can_be_taken_up_and_sent_on() -> void:
	_with_test_dir(func() -> void:
		var wire := Wire.new()
		var s := _sender(wire)
		var run := Rules.new_run({}, 31)
		var kept := RunLog.begin(run, PLAYER, VERSION)
		kept.mark(run, 10)
		kept.keep()
		for t in 5:
			s.step(float(t))
		eq(wire.calls.size(), 1, "the kept log is sent")
		wire.answer(200, GOOD % 0)
		eq(_file_of(kept).acked, 0.0, "confirmed whole, it stays")
		# The same sitting, after it was confirmed: a new sender would read the file and send nothing.
		var other := Wire.new()
		var later := _sender(other)
		for t in 5:
			later.step(float(t))
		eq(other.calls.size(), 0, "a log confirmed at its place is not sent again")
		# The run is taken up: the log is the current one, and what is played goes to the server.
		var taken := RunLog.take_up(Rules.from_json(Rules.to_json(run)), PLAYER, VERSION)
		eq(taken.id, kept.id, "the run's own log is gone on with")
		s.current = taken
		taken.hear(["drink"])
		taken.at.n = 1
		taken.keep()
		s.note(10.0, true)
		s.step(10.0)
		eq(wire.calls.size(), 2, "and is sent when it has more")
		eq(JSON.parse_string(wire.calls[1].body).moves.size(), 1, "with the new move")
		wire.answer(200, GOOD % 1)
		eq(taken.acked, 1, "and confirmed"))


func test_a_kept_log_taken_up_while_its_send_is_out_keeps_its_newer_file() -> void:
	_with_test_dir(func() -> void:
		var wire := Wire.new()
		var s := _sender(wire)
		var run := Rules.new_run({}, 32)
		var kept := RunLog.begin(run, PLAYER, VERSION)
		kept.mark(run, 10)
		kept.keep()
		for t in 5:
			s.step(float(t))
		eq(wire.calls.size(), 1, "the kept log is out")
		var taken := RunLog.take_up(Rules.from_json(Rules.to_json(run)), PLAYER, VERSION)
		s.current = taken
		taken.hear(["drink"])
		taken.at.n = 1
		taken.keep()
		wire.answer(200, GOOD % 0)
		eq(_file_of(taken).moves.size(), 1, "the answer for the copy read before does not write over the newer file")
		s.note(6.0, true)
		s.step(6.0)
		eq(wire.calls.size(), 2, "and the log taken up is sent"))
