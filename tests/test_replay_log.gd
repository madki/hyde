extends "res://tests/case.gd"
## The tool that plays a log again (scripts/replay_log.gd), on logs made here: a whole run
## is told round by round and comes to where its log stood, a log made to drift or holding a
## move the rules refuse is named, and the run it writes is one the game opens.

const ReplayLog := preload("res://scripts/replay_log.gd")
const GUARD := 6000


# Plays a whole run with a sim's player and returns its log, as it comes back from a file.
func log_of_a_run(seed_value: int, changes: Dictionary = {}) -> Dictionary:
	var player := SimPlayer.make("greedy")
	var run := Rules.new_run(changes, seed_value)
	var moves: Array = []
	run.heard = func(entry: Array) -> void: moves.append(entry)
	player.begin(run, seed_value)
	for i in GUARD:
		if run.phase == "end":
			break
		if run.phase != "play":
			player.between(run)
		elif not SimMoves.apply(run, player.choose(run)).get("ok", false):
			_fail("seed %d: the rules refused a move" % seed_value)
			break
	var record := {
		"v": 1, "version": "1.2.3+abc1234", "seed": run.seed0, "config": "", "changes": changes, "base": null,
		"moves": moves, "state": "ended", "ending": run.ending, "ended_by": run.ended_by,
		"at": {"n": moves.size(), "seed": run.seed, "night": run.night, "round": run.round, "phase": run.phase, "stance": run.stance, "score": run.score},
	}
	return JSON.parse_string(JSON.stringify(record))


static func lines_with(lines: Array, text: String) -> Array:
	return lines.filter(func(line: String) -> bool: return line.contains(text))


func test_a_whole_run_is_told_round_by_round() -> void:
	for changes: Dictionary in [{}, {"target_scale": 0.8, "craving_cap": 3}]:
		var record := log_of_a_run(7, changes)
		var n: int = record.moves.size()
		var res := ReplayLog.replay(record, -1, "1.2.3", "abc1234")
		eq([res.code, res.why, res.n], [0, "", n], "the log replays, all its moves")
		var run: RulesRun = res.run
		eq([run.seed, run.score], [int(record.at.seed), int(record.at.score)], "to where it stood")
		eq(lines_with(res.lines, "REPLAY OK: all %d moves" % n).size(), 1, "and says so")
		ok(lines_with(res.lines, "REPLAY OK")[0].contains("(night %d round %d, " % [run.night + 1, run.round + 1]), "with the night and round as the screen counts them")
		eq([int(record.at.night), int(record.at.round)], [run.night, run.round], "the log's own count is as it was")
		eq(lines_with(res.lines, "WARNING").size(), 0, "with no warning for its own version")
		ok(lines_with(res.lines, "1.2.3+abc1234 (the log), 1.2.3+abc1234 (this checkout)").size() == 1, "both versions are told")
		ok(lines_with(res.lines, "seed     7").size() == 1 and lines_with(res.lines, "moves    %d" % n).size() == 1, "and the seed and the count of moves")
		# Every round of the run, in order, with its score and target and how it ended.
		var told: Array = res.lines.filter(func(line: String) -> bool: return line.begins_with("night "))
		eq(told.size(), run.history.size(), "one line for each of the %d rounds" % run.history.size())
		var right: bool = told.size() == run.history.size()
		for i in mini(told.size(), run.history.size()):
			var h: Dictionary = run.history[i]
			var line: String = told[i]
			right = right and line.begins_with("night %d round %d " % [h.night + 1, h.round + 1]) \
					and line.contains(" %s" % h.how) and line.contains(" %d of %d " % [h.score, h.target])
		ok(right, "each says its night, round, score, target and how it ended")
		eq(lines_with(res.lines, "the run ended: %s, by %s" % [run.ending, run.ended_by]).size(), 1, "and the run's end is told")


func test_part_of_a_run() -> void:
	var record := log_of_a_run(7)
	var n: int = record.moves.size()
	var whole: Dictionary = ReplayLog.replay(record)
	var half := ReplayLog.replay(record, n / 2)
	eq([half.code, half.n], [0, n / 2], "half the moves are made")
	ok(lines_with(half.lines, "not held against").size() == 1, "and not held against the log's end")
	eq(half.run.to_dict(), RulesReplay.play(record, n / 2).run.to_dict(), "the run stands as the rules' replay leaves it")
	ok(half.run.history.size() < whole.run.history.size(), "with fewer rounds passed")
	eq(ReplayLog.replay(record, 0).run.to_dict(), Rules.new_run({}, 7).to_dict(), "no moves: the run as it began")
	eq(ReplayLog.replay(record, n + 50).n, n, "asked for more moves than there are, all are played")


func test_a_log_made_to_drift_is_named() -> void:
	var record := log_of_a_run(7)
	var n: int = record.moves.size()
	for key: String in ["seed", "score"]:
		var off := record.duplicate(true)
		off.at[key] += 1
		var res := ReplayLog.replay(off)
		eq([res.code, res.why, res.n], [1, "drift", n], "another %s at the end is drift" % key)
		var said: Array = lines_with(res.lines, "REPLAY DRIFTED")
		ok(said.size() == 1 and said[0].contains("move %d [\"%s\"" % [n, record.moves[n - 1][0]]) and not said[0].contains(".0") and said[0].contains(key), "which names the last move and the %s" % key)
		eq(ReplayLog.replay(off, n - 1).code, 0, "and only a whole replay can tell")
	var blind := record.duplicate(true)
	blind.erase("at")
	eq(ReplayLog.replay(blind).why, "drift", "a log that does not say where it stood cannot be held to it")


func test_a_refused_move_is_named() -> void:
	var record := log_of_a_run(7)
	var broken := record.duplicate(true)
	broken.moves[10] = ["leave_lab"] if record.moves[10][0] != "leave_lab" else ["drink"]
	var res := ReplayLog.replay(broken)
	eq([res.code, res.why, res.n], [1, "move", 10], "a move the rules refuse stops the replay")
	var said: Array = lines_with(res.lines, "REPLAY REFUSED")
	ok(said.size() == 1 and said[0].contains("move 11 %s" % JSON.stringify(broken.moves[10])), "and is named: %s" % str(said))
	eq(res.run.to_dict(), RulesReplay.play(record, 10).run.to_dict(), "the run stands as the moves before it left it")
	eq(ReplayLog.replay(broken, 10).code, 0, "the moves before it replay")


func test_another_version_and_what_is_not_a_log() -> void:
	var record := log_of_a_run(7)
	var res := ReplayLog.replay(record, -1, "1.2.4", "abc1234")
	eq(res.code, 0, "a log of another version replays while the rules are the same")
	eq(lines_with(res.lines, "WARNING: the log is of another version").size(), 1, "with a warning")
	eq(lines_with(ReplayLog.replay(record, -1, "1.2.3+abc1234").lines, "WARNING").size(), 0, "a build's own version needs no commit beside it")
	record.at.n += 2
	eq(lines_with(ReplayLog.replay(record).lines, "WARNING: the log says it stood after").size(), 1, "a count of moves that is not the log's is told")
	for bad: Variant in [null, "log", {}, {"seed": 1}, {"seed": 1, "changes": {"no_such_number": 1}, "moves": []}]:
		res = ReplayLog.replay(bad)
		ok(res.code == 1 and res.why == "log" and res.run == null, "no replay of %s" % JSON.stringify(bad))
	eq(ReplayLog.read_log("user://no_such_log.json"), null, "a file that is not there is no log")


func test_the_run_written_is_one_the_game_opens() -> void:
	var record := log_of_a_run(7)
	var upto: int = record.moves.size() / 2
	var res := ReplayLog.replay(record, upto)
	var log_path := "user://test_replay_log_%d.json" % Time.get_ticks_usec()
	var run_path := "user://test_replay_run_%d.json" % Time.get_ticks_usec()
	var file := FileAccess.open(log_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(record))
	file.close()
	eq(ReplayLog.read_log(log_path), record, "a log is read from its file")
	ok(ReplayLog.write_run(res.run, run_path), "the run is written")
	var kept := RunSave.read_file(run_path)
	ok(not kept.is_empty(), "and read as the game reads a run named on its command line")
	if not kept.is_empty():
		eq(kept.run.to_dict(), res.run.to_dict(), "the same run")
		eq(kept.story, [], "with nothing told yet")
	ok(not ReplayLog.write_run(res.run, "user://no_such_folder/run.json"), "a file that cannot be written is said")
	for p: String in [log_path, run_path]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
