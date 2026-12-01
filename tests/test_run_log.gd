extends "res://tests/case.gd"
## A run's log and its file (RunLog): begun, heard, marked and kept, it reads back the same and
## plays the run again; a run taken up goes on with the log that stands where it stands, and
## begins a new one from the run for any other; the folder is kept tidy; and a folder or a
## file that cannot be used is never more than a warning.

const PLAYER := "0123456789abcdef0123456789abcdef"
const OTHER := "ffffffffffffffffffffffffffffffff"
const VERSION := "1.0.0+test"
const GUARD := 4000
# The sim's player that plays the runs: one whose runs last.
const SIM := "persona"


# Runs `body` with RunLog.dir pointed at a folder of its own, removed afterwards.
func _with_test_dir(body: Callable) -> void:
	var kept := RunLog.dir
	var root := "user://test_runlogs_%d" % Time.get_ticks_usec()
	RunLog.dir = root.path_join("logs")
	body.call()
	_clear(root)
	RunLog.dir = kept


# Removes a folder and all that is in it.
func _clear(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for name: String in DirAccess.get_directories_at(path):
		_clear(path.path_join(name))
	for name: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(name))
	DirAccess.remove_absolute(path)


func _write(name: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(RunLog.dir)
	var file := FileAccess.open(RunLog.dir.path_join(name), FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _files() -> Array:
	var names := Array(DirAccess.get_files_at(RunLog.dir)) if DirAccess.dir_exists_absolute(RunLog.dir) else []
	names.sort()
	return names


func _file_of(record: RunLog) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(RunLog.dir.path_join(record.id + ".json")))


# Plays the run on with a sim's player until at least `count` more moves are made and the run
# is at rest in a round, or has ended.
func _play_on(run: RulesRun, player: SimPlayer, record: RunLog, count: int) -> void:
	var want := record.moves.size() + count
	for i in GUARD:
		if run.phase == "end" or (run.phase == "play" and record.moves.size() >= want):
			return
		if run.phase != "play":
			player.between(run)
		elif not SimMoves.apply(run, player.choose(run)).get("ok", false):
			_fail("the rules refused a move")
			return


# A run begun with a log and played some moves on, marked and kept.
# Returns {run, player, log}.
func _begun(seed_value: int, count: int = 12) -> Dictionary:
	var run := Rules.new_run({}, seed_value)
	var player := SimPlayer.make(SIM)
	var record := RunLog.begin(run, PLAYER, VERSION)
	player.begin(run, seed_value)
	_play_on(run, player, record, count)
	record.mark(run, 60)
	record.keep()
	return {"run": run, "player": player, "log": record}


# The run as it comes back from its save.
func _saved(run: RulesRun) -> RulesRun:
	return Rules.from_json(Rules.to_json(run))


func test_a_log_begun_heard_marked_and_kept_reads_back_the_same() -> void:
	_with_test_dir(func() -> void:
		var changes := {"target_scale": 0.8, "craving_cap": 3}
		var run := Rules.new_run(changes, 7)
		var player := SimPlayer.make(SIM)
		var record := RunLog.begin(run, PLAYER, VERSION, "2026-a", changes)
		eq(record.id.length(), 32, "an id of 32 characters")
		ok(record.id.is_valid_hex_number(), "an id in hex")
		ok(record.id != RunLog.begin(Rules.new_run({}, 7), PLAYER, VERSION).id, "each log has an id of its own")
		eq(record.base, null, "a log begun with its run has no base")
		eq(record.at.n, 0, "no moves yet")
		eq(_files(), [], "beginning a log writes no file")
		player.begin(run, 7)
		_play_on(run, player, record, 15)
		ok(record.moves.size() >= 15, "the run's moves are heard")
		eq(_files(), [], "hearing a move writes no file")
		eq(record.at.n, 0, "hearing a move does not mark the log")
		record.mark(run, 512)
		eq(record.at, {"n": record.moves.size(), "seed": run.seed, "night": run.night, "round": run.round,
				"phase": run.phase, "stance": run.stance, "score": run.score}, "where the run stands")
		record.acked = 3
		record.keep()
		eq(_files(), [record.id + ".json"], "one file, named by the id, and nothing beside it")

		var sent: Dictionary = JSON.parse_string(record.body())
		var keys := sent.keys()
		keys.sort()
		eq(keys, ["after", "at", "base", "changes", "config", "ended_by", "ending", "id", "moves", "platform",
				"player", "secs", "seed", "state", "v", "version"], "the body's fields")
		eq([sent.v, sent.id, sent.player, sent.version, sent.config, sent.state, sent.secs],
				[1.0, record.id, PLAYER, VERSION, "2026-a", "playing", 512.0], "the body's values")
		eq(sent.platform, OS.get_name().to_lower(), "the platform")
		eq(sent.seed, float(run.seed0), "the seed the run began with")
		var file := _file_of(record)
		eq([file.acked, file.acked_ended], [3.0, false], "the file holds what the server confirmed")
		file.erase("acked")
		file.erase("acked_ended")
		eq(file, sent, "the file is the body, with those two beside it")

		var back := RunLog.take_up(_saved(run), OTHER, VERSION)
		eq(back.body(), record.body(), "the log reads back the same")
		eq([back.acked, back.acked_ended], [3, false], "and what the server confirmed with it")
		var again := RulesReplay.play(JSON.parse_string(back.body()))
		ok(again.ok and again.n == record.moves.size(), "the log read back plays the run again (%s)" % again.why)
		ok(same(again.run, run), "to the same run"))


func test_a_log_marks_the_end_of_its_run() -> void:
	_with_test_dir(func() -> void:
		var run := Rules.new_run({}, 3)
		var player := SimPlayer.make(SIM)
		var record := RunLog.begin(run, PLAYER, VERSION)
		player.begin(run, 3)
		_play_on(run, player, record, GUARD)
		eq(run.phase, "end", "the run is played to its end")
		record.mark(run, 900)
		eq([record.state, record.ending, record.ended_by], ["ended", run.ending, run.ended_by], "the log has ended as the run has")
		var again := RulesReplay.play(JSON.parse_string(record.body()))
		ok(again.ok and same(again.run, run), "the whole run plays again from its log (%s)" % again.why))


func test_take_up_goes_on_with_the_log_at_the_runs_place() -> void:
	_with_test_dir(func() -> void:
		var begun := _begun(11)
		var first: RunLog = begun.log
		var run := _saved(begun.run)
		var record := RunLog.take_up(run, OTHER, VERSION)
		eq(record.id, first.id, "the same log")
		eq(record.player, PLAYER, "which keeps the player it was begun with")
		eq(record.base, null, "and begins where it began")
		eq(record.secs, 60, "with the seconds played so far")
		var n := record.moves.size()
		_play_on(run, begun.player, record, 6)
		ok(record.moves.size() >= n + 6, "the run taken up is heard by its log")
		record.mark(run, 90)
		record.keep()
		eq(_files(), [first.id + ".json"], "still one file")
		var again := RulesReplay.play(_file_of(record))
		ok(again.ok and same(again.run, run), "both sittings play again as one run (%s)" % again.why))


func test_take_up_drops_moves_heard_after_the_run_was_last_at_rest() -> void:
	_with_test_dir(func() -> void:
		var begun := _begun(12)
		var first: RunLog = begun.log
		var rest := _saved(begun.run)
		var n := first.moves.size()
		# Moves made and kept, but the run was never marked or saved after them.
		_play_on(begun.run, begun.player, first, 2)
		first.keep()
		ok(first.moves.size() > n, "the file holds moves past the last rest")
		var record := RunLog.take_up(rest, PLAYER, VERSION)
		eq(record.id, first.id, "the same log")
		eq(record.moves.size(), n, "without the moves the run did not keep")
		var again := RulesReplay.play(JSON.parse_string(record.body()))
		ok(again.ok and same(again.run, rest), "it plays again to the run taken up (%s)" % again.why))


# Holds a log against a run it was begun from in the middle.
func _check_from_base(record: RunLog, run: RulesRun, label: String) -> void:
	ok(same(RulesReplay.begin(JSON.parse_string(record.body())), run), "%s: a new log begins from the run as it stands" % label)
	eq(record.moves, [], "%s: with no moves" % label)
	eq(record.player, OTHER, "%s: for the player given" % label)
	eq(record.at.n, 0, "%s: marked at its base" % label)
	eq(record.at.seed, run.seed, "%s: at the run's place" % label)
	var player := SimPlayer.make(SIM)
	player.begin(run, 5)
	_play_on(run, player, record, 5)
	record.mark(run, 30)
	var again := RulesReplay.play(JSON.parse_string(record.body()))
	ok(again.ok and same(again.run, run), "%s: the log plays on from its base (%s)" % [label, again.why])


func test_take_up_begins_from_the_run_when_no_log_is_its_own() -> void:
	_with_test_dir(func() -> void:
		var run := Rules.new_run({}, 21)
		var missing := RunLog.take_up(run, OTHER, VERSION)
		eq(missing.after, "", "no folder: no log to follow")
		_check_from_base(missing, run, "no folder")
		eq(_files(), [], "taking a run up writes no file"))

	_with_test_dir(func() -> void:
		var begun := _begun(22)
		var first: RunLog = begun.log
		_write(first.id + ".json", FileAccess.get_file_as_string(RunLog.dir.path_join(first.id + ".json")).left(200))
		var run := _saved(begun.run)
		var record := RunLog.take_up(run, OTHER, VERSION)
		ok(record.id != first.id, "a broken file: a new log")
		eq(record.after, "", "a broken file: not a log to follow")
		_check_from_base(record, run, "a broken file"))

	_with_test_dir(func() -> void:
		var begun := _begun(23)
		var run := Rules.new_run({}, 24)
		var record := RunLog.take_up(run, OTHER, VERSION)
		ok(record.id != begun.log.id, "a log of another seed: a new log")
		eq(record.after, "", "a log of another seed: not a log to follow")
		_check_from_base(record, run, "a log of another seed"))

	_with_test_dir(func() -> void:
		# The log is behind: the run went on after the log was last kept.
		var begun := _begun(25)
		var first: RunLog = begun.log
		_play_on(begun.run, begun.player, first, 4)
		var run := _saved(begun.run)
		var record := RunLog.take_up(run, OTHER, VERSION)
		ok(record.id != first.id, "a log behind: a new log")
		eq(record.after, first.id, "a log behind: the new log follows it")
		eq(record.secs, 60, "a log behind: the seconds played go on")
		_check_from_base(record, run, "a log behind"))

	_with_test_dir(func() -> void:
		# The log is ahead: it was kept after the run was last saved.
		var begun := _begun(26, 4)
		var first: RunLog = begun.log
		var run := _saved(begun.run)
		_play_on(begun.run, begun.player, first, 2)
		first.mark(begun.run, 75)
		first.keep()
		eq(first.state, "playing", "a log ahead: its run is still played")
		var record := RunLog.take_up(run, OTHER, VERSION)
		ok(record.id != first.id, "a log ahead: a new log")
		eq(record.after, first.id, "a log ahead: the new log follows it")
		_check_from_base(record, run, "a log ahead"))

	_with_test_dir(func() -> void:
		var begun := _begun(27)
		var run := _saved(begun.run)
		var record := RunLog.take_up(run, OTHER, "2.0.0+other")
		ok(record.id != begun.log.id, "a log of another version: a new log")
		eq(record.after, begun.log.id, "a log of another version: the new log follows it")
		eq(record.version, "2.0.0+other", "a log of another version: the new log is of this one")
		_check_from_base(record, run, "a log of another version"))

	_with_test_dir(func() -> void:
		var run := Rules.new_run({}, 28)
		var player := SimPlayer.make(SIM)
		var first := RunLog.begin(run, PLAYER, VERSION)
		player.begin(run, 28)
		_play_on(run, player, first, GUARD)
		first.mark(run, 400)
		first.keep()
		var record := RunLog.take_up(run, OTHER, VERSION)
		ok(record.id != first.id, "a log that has ended is not gone on with")
		eq(record.after, "", "nor followed"))


func test_a_new_log_follows_the_newest_of_its_seed() -> void:
	_with_test_dir(func() -> void:
		var old := _begun(31, 4)
		# A file's age is kept to the second.
		OS.delay_msec(1100)
		var newer := _begun(31, 9)
		_begun(32, 6)
		var record := RunLog.take_up(Rules.new_run({}, 31), OTHER, VERSION)
		eq(record.after, newer.log.id, "the newest log of the run's seed")
		ok(record.after != old.log.id, "not an older one"))


func test_tidy_removes_what_does_not_read_as_a_log() -> void:
	_with_test_dir(func() -> void:
		var good: RunLog = _begun(41).log
		var text := FileAccess.get_file_as_string(RunLog.dir.path_join(good.id + ".json"))
		var other_id := "00000000000000000000000000000001"
		_write("notes.txt", "not a log")
		_write(good.id + ".json.new", text)
		_write("empty.json", "")
		_write("broken.json", text.left(100))
		_write("list.json", "[1, 2, 3]")
		_write("bytes.json", "")
		var raw := FileAccess.open(RunLog.dir.path_join("bytes.json"), FileAccess.WRITE)
		raw.store_buffer(PackedByteArray([0xff, 0xfe, 0x00, 0x80, 0xc3]))
		raw.close()
		# A log under another log's name, and logs with a field gone or of the wrong kind.
		_write(other_id + ".json", text)
		var data: Dictionary = JSON.parse_string(text)
		var n := 2
		for change: Array in [["moves", null], ["at", {}], ["state", "resting"], ["v", 2], ["seed", "7"], ["base", 4]]:
			var id := "0000000000000000000000000000000%d" % n
			var bad := data.duplicate(true)
			bad.id = id
			bad[change[0]] = change[1]
			_write(id + ".json", JSON.stringify(bad))
			n += 1
		eq(_files().size(), 14, "the folder before")
		RunLog.tidy(good.id)
		eq(_files(), [good.id + ".json"], "only the log is left"))


func test_tidy_removes_files_too_long() -> void:
	_with_test_dir(func() -> void:
		var good: RunLog = _begun(42).log
		var long := RunLog.begin(Rules.new_run({}, 43), PLAYER, VERSION)
		long.version = "x".repeat(RunLog.FILE_CHARS)
		long.keep()
		var huge := RunLog.begin(Rules.new_run({}, 44), PLAYER, VERSION)
		huge.version = "x".repeat(RunLog.FILE_CHARS * 4)
		huge.keep()
		# A log with words outside ASCII is still a log.
		var words := RunLog.begin(Rules.new_run({}, 45), PLAYER, "1.0.0+\u00e9t\u00e9\u2014\U01f600")
		words.keep()
		eq(RunLog.take_up(Rules.new_run({}, 45), OTHER, VERSION).after, words.id, "a log with words outside ASCII is read")
		DirAccess.remove_absolute(RunLog.dir.path_join(words.id + ".json"))
		eq(_files().size(), 3, "the folder before")
		var record := RunLog.take_up(Rules.new_run({}, 43), OTHER, VERSION)
		eq(record.after, "", "a file too long is not read as a log")
		RunLog.tidy()
		eq(_files(), [good.id + ".json"], "the files too long are gone"))


func test_tidy_removes_ended_logs_the_server_has_whole_and_leaves_the_kept_runs() -> void:
	_with_test_dir(func() -> void:
		var resting := _begun(51)
		var whole: RunLog = resting.log
		whole.acked = whole.at.n
		whole.keep()
		var over: RunLog = _begun(55).log
		over.state = "ended"
		over.acked = over.at.n
		over.keep()
		var over_unsent: RunLog = _begun(56).log
		over_unsent.state = "ended"
		over_unsent.keep()
		var part: RunLog = _begun(52).log
		part.acked = part.at.n - 1
		part.keep()
		var never: RunLog = _begun(53).log
		var current: RunLog = _begun(54).log
		current.acked = current.at.n
		current.keep()
		RunLog.tidy()
		var want := [whole.id + ".json", over_unsent.id + ".json", part.id + ".json", never.id + ".json", current.id + ".json"]
		want.sort()
		eq(_files(), want, "an ended log confirmed whole is gone; a playing one stays, confirmed or not")
		eq(RunLog.take_up(_saved(resting.run), PLAYER, VERSION).id, whole.id, "so a kept run's log, confirmed whole, is gone on with")
		RunLog.tidy(current.id, true)
		want = [over_unsent.id + ".json", part.id + ".json", never.id + ".json", current.id + ".json"]
		want.sort()
		eq(_files(), want, "once a new run has begun, a playing log confirmed whole goes too, but not the current one"))


func test_tidy_keeps_the_newest_ten() -> void:
	_with_test_dir(func() -> void:
		var old: Array = []
		for i in 3:
			old.append(_begun(60 + i, 3).log.id + ".json")
		# A file's age is kept to the second.
		OS.delay_msec(1100)
		var new: Array = []
		for i in 9:
			new.append(_begun(70 + i, 3).log.id + ".json")
		new.sort()
		eq(_files().size(), 12, "twelve logs")
		# The current log is kept however old it is, and is one of the ten.
		RunLog.tidy(old[0].get_basename())
		var want := new + [old[0]]
		want.sort()
		eq(_files(), want, "the nine newest and the current one")
		RunLog.tidy()
		eq(_files(), want, "ten logs are left as they are")
		for i in 2:
			_begun(80 + i, 3)
		RunLog.tidy()
		eq(_files().size(), 10, "ten again, with no current log")
		ok(not _files().has(old[0]), "the oldest is the one that went"))


func test_kept_reads_a_log_by_its_id() -> void:
	_with_test_dir(func() -> void:
		eq(RunLog.kept(PLAYER), null, "no folder: null")
		var begun := _begun(71, 6)
		var record: RunLog = begun.log
		record.acked = 4
		record.acked_ended = true
		record.keep()
		var read := RunLog.kept(record.id)
		ok(read != null, "the log is read")
		if read != null:
			eq(read.body(), record.body(), "and its body is the same to the letter")
			eq([read.id, read.acked, read.acked_ended], [record.id, 4, true], "with what is kept beside it")
		var text := FileAccess.get_file_as_string(RunLog.dir.path_join(record.id + ".json"))
		_write(OTHER + ".json", text)
		_write("00000000000000000000000000000002.json", text.left(100))
		_write("00000000000000000000000000000003.json", "")
		_write("notes.json", text)
		for id: String in [OTHER, "00000000000000000000000000000002", "00000000000000000000000000000003", "00000000000000000000000000000004", "notes", "", "../" + record.id, record.id + ".json", record.id.to_upper() + "x"]:
			eq(RunLog.kept(id), null, "not a log, or not an id: %s" % id))


func test_kept_ids_lists_the_files_named_as_logs_oldest_first() -> void:
	_with_test_dir(func() -> void:
		eq(RunLog.kept_ids(), [] as Array[String], "no folder: none")
		var old: RunLog = _begun(72, 2).log
		_write("00000000000000000000000000000005.json", "not a log, but named as one")
		_write("notes.txt", "x")
		_write("short.json", "{}")
		_write(old.id + ".json.new", "x")
		# A file's age is kept to the second.
		OS.delay_msec(1100)
		var newer: RunLog = _begun(73, 2).log
		var ids := RunLog.kept_ids()
		eq(ids.size(), 3, "the three files named as logs, and no other")
		eq(ids[-1], newer.id, "the newest last")
		ok(ids.has(old.id) and ids.has("00000000000000000000000000000005"), "the older two before it"))


func test_remove_removes_one_logs_file() -> void:
	_with_test_dir(func() -> void:
		var one: RunLog = _begun(74, 2).log
		var other: RunLog = _begun(75, 2).log
		_write("notes.txt", "x")
		RunLog.remove(one.id)
		eq(_files(), [other.id + ".json", "notes.txt"], "that file and no other")
		RunLog.remove(one.id)
		RunLog.remove("notes")
		RunLog.remove("../notes.txt")
		RunLog.remove("")
		eq(_files(), [other.id + ".json", "notes.txt"], "a log that is gone and a name that is no id: nothing"))
	RunLog.remove(PLAYER)


func test_a_dead_log_hears_marks_and_keeps_nothing() -> void:
	_with_test_dir(func() -> void:
		var begun := _begun(76, 4)
		var record: RunLog = begun.log
		var body := record.body()
		RunLog.remove(record.id)
		record.dead = true
		record.hear(["drink"])
		_play_on(begun.run, begun.player, record, 3)
		record.mark(begun.run, 500)
		record.keep()
		eq(record.body(), body, "it is as it was")
		eq(_files(), [], "and has no file"))


func test_forget_all_removes_every_file() -> void:
	_with_test_dir(func() -> void:
		RunLog.forget_all()
		ok(not DirAccess.dir_exists_absolute(RunLog.dir), "with no folder, nothing is done")
		_begun(91)
		_begun(92)
		_write("notes.txt", "not a log")
		eq(_files().size(), 3, "the folder before")
		RunLog.forget_all()
		eq(_files(), [], "nothing is left"))


func test_a_log_too_long_hears_no_more() -> void:
	_with_test_dir(func() -> void:
		var run := Rules.new_run({}, 95)
		var record := RunLog.begin(run, PLAYER, VERSION)
		ok(not JSON.parse_string(record.body()).has("full"), "a log with room does not say it is full")
		record.mark(run, 1)
		var guard := 0
		while not record.full and guard < 100000:
			record.hear(["play", [10, 11, 12, 13, 14]])
			guard += 1
		ok(record.full, "the log fills")
		var n := record.moves.size()
		var length := record.body().length()
		ok(length > RunLog.FULL_CHARS and length < RunLog.FILE_CHARS, "at its limit, under a file's (%d)" % length)
		record.hear(["drink"])
		eq(record.moves.size(), n, "a full log hears no more")
		eq(JSON.parse_string(record.body()).get("full"), true, "and says so")
		record.mark(run, 2)
		eq([record.at.n, record.moves.size(), record.secs], [0, 0, 2], "it ends at the last place it knew whole")
		record.keep()
		var next := RunLog.take_up(run, OTHER, VERSION)
		ok(next.id != record.id, "a full log is not gone on with")
		eq(next.after, record.id, "a new log follows it"))


func test_a_folder_that_cannot_be_used_is_only_a_warning() -> void:
	_with_test_dir(func() -> void:
		# A file stands where the folder should be.
		var root := RunLog.dir
		_write("in_the_way", "a file")
		RunLog.dir = root.path_join("in_the_way")
		var run := Rules.new_run({}, 97)
		var record := RunLog.begin(run, PLAYER, VERSION)
		record.hear(["drink"])
		record.mark(run, 5)
		record.keep()
		RunLog.tidy(record.id)
		RunLog.forget_all()
		var next := RunLog.take_up(run, OTHER, VERSION)
		eq(next.after, "", "no log is found there")
		ok(next.base != null, "and the run is taken up with a new log")
		next.keep()
		RunLog.dir = root
		eq(_files(), ["in_the_way"], "nothing was written")

		# A folder stands where the log's file should be.
		DirAccess.make_dir_recursive_absolute(root.path_join(record.id + ".json"))
		DirAccess.make_dir_recursive_absolute(root.path_join(record.id + ".json.new"))
		record.keep()
		RunLog.tidy()
		eq(_files(), [], "tidy clears the files it can")
		ok(DirAccess.dir_exists_absolute(root.path_join(record.id + ".json")), "and leaves folders be")

		# No run, and moves that are not moves.
		var none := RunLog.begin(null, PLAYER, VERSION)
		none.hear(null)
		none.mark(null, 3)
		ok(none.body() != "", "a log of no run is still a log")
		ok(RunLog.take_up(null, PLAYER, VERSION) != null, "taking up no run gives a log"))


# Ten logs of one run in the folder, each of about `chars` characters and standing where the
# run stands. Returns the run.
func _ten_logs(chars: int) -> RulesRun:
	var run := Rules.new_run({}, 99)
	for i in 10:
		var record := RunLog.begin(run, PLAYER, VERSION)
		while record._chars < chars:
			record.hear(["play", [10, 11, 12, 13, 14]])
		record.mark(run, 1)
		record.keep()
	return run


# The milliseconds it takes to take the run up, to take up a run that has no log there, and to
# tidy the folder, in that order.
func _timed(run: RulesRun) -> Array:
	var t0 := Time.get_ticks_usec()
	var record := RunLog.take_up(run, PLAYER, VERSION)
	var t1 := Time.get_ticks_usec()
	RunLog.tidy(record.id)
	var t2 := Time.get_ticks_usec()
	ok(record.base == null and record.at.n > 0, "the run is taken up with one of the ten")
	eq(_files().size(), 10, "the ten are left")
	# A run that none of the ten is the log of: every file is read.
	var t3 := Time.get_ticks_usec()
	var other := RunLog.take_up(Rules.new_run({}, 98), PLAYER, VERSION)
	var t4 := Time.get_ticks_usec()
	ok(other.base != null and other.after == "", "a run of another seed begins a new log")
	return [(t1 - t0) / 1000.0, (t4 - t3) / 1000.0, (t2 - t1) / 1000.0]


func test_reading_the_folder_is_quick() -> void:
	_with_test_dir(func() -> void:
		var usual := _timed(_ten_logs(15000))
		print("  ten logs of 15,000 characters: take_up %.1f ms, take_up with no log its own %.1f ms, tidy %.1f ms" % usual)
		ok(usual.max() < 100.0, "ten usual logs are read in under 100 ms each way"))
	_with_test_dir(func() -> void:
		var long := _timed(_ten_logs(RunLog.FULL_CHARS - 1000))
		print("  ten logs of 149,000 characters: take_up %.1f ms, take_up with no log its own %.1f ms, tidy %.1f ms" % long))
