extends "res://tests/case.gd"
## The proof that a run can be played again from what its listener heard: whole runs by the
## sims' players and the recorded runs, heard, then replayed to the same run all the way
## down. Also that hearing changes nothing: not the run, not its save, not its copies.

const Golden := preload("res://tests/golden.gd")

const SEEDS: Array[int] = [1, 2, 3, 11, 29, 404, 2026]
const CHANGED := {"first_night_scale": 1.0, "target_scale": 0.8, "craving_cap": 3, "restraint_limit": 4}
const GUARD := 6000
# Targets no play reaches, so that a round goes on.
const LONG := {"first_night_scale": 50.0}


# Hears a run: every move, and the run as it stood after each.
class Ear:
	var run: RulesRun
	var moves: Array = []
	var after: Array = []
	var keep := true

	func _init(of: RulesRun) -> void:
		run = of
		run.heard = hear

	func hear(entry: Array) -> void:
		moves.append(entry)
		if keep:
			after.append(run.to_dict())


# The log of a heard run, from its start or from `base`.
static func log_of(ear: Ear, changes: Dictionary, base: Variant = null) -> Dictionary:
	var run := ear.run
	return {
		"seed": run.seed0, "changes": changes, "base": base, "moves": ear.moves,
		"at": {"n": ear.moves.size(), "seed": run.seed, "score": run.score},
	}


# A log as it comes back from a file: JSON, where a whole number is a float.
static func through_json(record: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(record))


# Plays a whole run with a sim's player, heard. Returns the Ear.
func played(spec: String, changes: Dictionary, seed_value: int) -> Ear:
	var player := SimPlayer.make(spec)
	var run := Rules.new_run(changes, seed_value)
	var ear := Ear.new(run)
	player.begin(run, seed_value)
	for i in GUARD:
		if run.phase == "end":
			break
		if run.phase != "play":
			player.between(run)
		elif not SimMoves.apply(run, player.choose(run)).get("ok", false):
			_fail("%s, seed %d: the rules refused a move" % [spec, seed_value])
			break
	return ear


# Replays a heard run, at its end and at a move in the middle, and holds each against the
# run as it stood then.
func check_replay(ear: Ear, record: Dictionary, label: String) -> void:
	var n := ear.moves.size()
	for way: Array in [["as heard", record], ["from JSON", through_json(record)]]:
		var whole := RulesReplay.play(way[1])
		var name := "%s, %s" % [label, way[0]]
		ok(whole.ok and whole.n == n and whole.why == "", "%s: all %d moves replay (%s at %d)" % [name, n, whole.why, whole.n])
		if whole.run == null:
			continue
		eq(whole.run.to_dict(), ear.run.to_dict(), "%s: the same run at the end" % name)
		for upto: int in [0, 1, n / 2, n - 1]:
			if upto < 0 or upto > n:
				continue
			var part := RulesReplay.play(way[1], upto)
			ok(part.ok and part.n == upto, "%s: %d moves replay" % [name, upto])
			if upto > 0 and part.run != null:
				eq(part.run.to_dict(), ear.after[upto - 1], "%s: the same run after move %d" % [name, upto])


func test_whole_runs_replay() -> void:
	var names := {}
	var moves := 0
	var ended := 0
	for spec: String in ["greedy", "persona"]:
		for seed_value in SEEDS:
			var ear := played(spec, {}, seed_value)
			check_replay(ear, log_of(ear, {}), "%s, seed %d" % [spec, seed_value])
			moves += ear.moves.size()
			ended += 1 if ear.run.phase == "end" else 0
			for m: Array in ear.moves:
				names[m[0]] = true
	eq(ended, 2 * SEEDS.size(), "every run was played to its end")
	ok(moves > 400, "%d moves were heard and replayed" % moves)
	ok(names.has("play") and names.has("continue_result"), "plays and rounds among them: %s" % JSON.stringify(names.keys()))


func test_whole_runs_with_changes_replay() -> void:
	for spec: String in ["greedy", "persona"]:
		for seed_value in SEEDS:
			var ear := played(spec, CHANGED, seed_value)
			var record := log_of(ear, CHANGED)
			check_replay(ear, record, "%s with changes, seed %d" % [spec, seed_value])
			eq(ear.run.dials.craving_cap, 3, "the run was played by the changed numbers")
			# The same moves on the game's own numbers are another run.
			record.changes = {}
			var plain := RulesReplay.play(record)
			ok(not plain.ok, "%s, seed %d: without its changes the log does not replay" % [spec, seed_value])


# The recorded runs make every move there is, allowed and refused: each one the rules
# accept is heard once, by its name, and none they refuse.
func test_recorded_runs_are_heard_and_replay() -> void:
	var names := {}
	var heard := 0
	var same_runs := 0
	var runs := Golden.runs()
	for i in runs.size():
		var record: Dictionary = runs[i]
		var run := Golden.begin(record)
		var base := run.to_dict()
		var ear := Ear.new(run)
		ear.keep = false
		var right := true
		for move: Array in record.moves:
			var before := ear.moves.size()
			var accepted := Golden.apply(run, move)
			if ear.moves.size() - before != (1 if accepted else 0):
				right = false
		ok(right, "run %d: a move is heard once when it is made, and not when refused" % i)
		for m: Array in ear.moves:
			names[m[0]] = true
		heard += ear.moves.size()
		var again := RulesReplay.play(through_json(log_of(ear, {}, base)))
		if again.ok and again.n == ear.moves.size() and same(again.run.to_dict(), run.to_dict()):
			same_runs += 1
		else:
			_fail("run %d does not replay from what was heard (%s at move %d)" % [i, again.why, again.n])
	checks += 1
	eq(same_runs, runs.size(), "every recorded run replays from its heard moves to the same run (%d moves)" % heard)
	for name: String in RulesReplay.MOVES:
		ok(names.has(name), "the move '%s' is heard by name" % name)
	eq(RulesReplay.MOVES.size(), 17, "and those are the seventeen")
	eq(names.size(), 17, "and nothing else is heard")


func test_what_is_heard() -> void:
	var run := fresh(LONG, 5)
	var ear := Ear.new(run)
	var ids: Array = Rules.best(run).ids
	var given := ids.duplicate()
	ok(Rules.play(run, ids).ok, "a play is made")
	eq(ear.moves, [["play", given]], "and heard with its cards")
	ids.clear()
	eq(ear.moves[0][1], given, "the cards heard are the listener's own")
	ok(not Rules.play(run, [99999]).ok and not Rules.take_salt(run).ok and not Rules.leave_lab(run).ok, "moves are refused")
	eq(ear.moves.size(), 1, "and not heard")
	var away: Array = [run.hand[0]]
	ok(Rules.discard(run, away).ok, "a discard is made")
	eq(ear.moves[1], ["discard", away], "and heard")
	# A search's play is the same move.
	var fast := fresh(LONG, 5)
	var fast_ear := Ear.new(fast)
	ok(Rules.play_fast(fast, given).ok, "a search's play is made")
	eq(fast_ear.moves, [["play", given]], "and heard as a play")
	# The listener is called when the move is done.
	eq(ear.after[0], RulesReplay.play(log_of(ear, written_to(LONG)), 1).run.to_dict(), "the listener sees the run after the move")


func test_a_listener_changes_nothing() -> void:
	var plain := fresh(LONG, 9)
	var with := fresh(LONG, 9)
	var ear := Ear.new(with)
	eq(with.to_dict(), plain.to_dict(), "a run's data is the same with a listener")
	ok(not with.to_dict().has("heard"), "the listener is not in it")
	eq(Rules.to_json(with), Rules.to_json(plain), "and so is its save")
	for i in 3:
		var a := Rules.play(plain, Rules.best(plain).ids)
		var b := Rules.play(with, Rules.best(with).ids)
		eq(b, a, "play %d returns the same" % (i + 1))
	eq(with.to_dict(), plain.to_dict(), "the same run after three plays")
	eq(ear.moves.size(), 3, "three plays heard")
	# Copies are not listened to.
	ok(with.heard.is_valid() and not plain.heard.is_valid(), "the run has its listener, a plain run none")
	for copy: RulesRun in [with.copy(), with.copy_fast(), RulesRun.from_dict(with.to_dict()), Rules.from_json(Rules.to_json(with))]:
		ok(not copy.heard.is_valid(), "a copy has no listener")
		ok(Rules.play(copy, Rules.best(copy).ids).ok, "a play on a copy is made")
	eq(ear.moves.size(), 3, "and what is played on copies is not heard")
	# A listener that is gone is skipped.
	var gone := fresh(LONG, 9)
	gone.heard = Callable(Node.new(), "nothing_here")
	gone.heard.get_object().free()
	ok(Rules.play(gone, Rules.best(gone).ids).ok, "a play with a listener that is gone is made")


func test_step_refuses() -> void:
	var run := fresh({}, 3)
	var before := run.to_dict()
	var hand: Array = run.hand
	for entry: Variant in [
		null, "play", [], [7], ["nothing"], ["start_round"], ["new_run"], ["play_fast", [hand[0]]],
		["play"], ["play", hand[0]], ["play", ["a"]], ["play", [1.5]], ["play", [hand[0]], 1],
		["drink", 1], ["continue_result"], ["continue_result", "0"], ["buy_card", "1"], ["buy_card", 0.5],
		["alley_habit", 1], ["strike", null], ["play", [99999]], ["take_salt"], ["leave_lab"], ["continue_result", null],
	]:
		ok(not RulesReplay.step(run, entry), "refused: %s" % JSON.stringify(entry))
	eq(run.to_dict(), before, "and the run is as it was")
	ok(not RulesReplay.step(null, ["drink"]), "no run, no move")
	ok(RulesReplay.step(run, ["discard", [float(hand[0])]]), "a card's id may be a whole number as JSON gives it")


func test_logs_that_cannot_be_read() -> void:
	for record: Variant in [
		null, "log", {}, {"seed": 1}, {"seed": 1, "moves": "none"}, {"moves": []}, {"seed": 1.5, "moves": []},
		{"seed": "1", "moves": []}, {"seed": 1, "changes": [], "moves": []},
		{"seed": 1, "changes": {"no_such_number": 1}, "moves": []}, {"seed": 1, "changes": {"plays": 0}, "moves": []},
		{"seed": 1, "base": "run", "moves": []}, {"seed": 1, "base": {"v": 1}, "moves": []},
	]:
		ok(RulesReplay.begin(record) == null, "no run from %s" % JSON.stringify(record))
		var res := RulesReplay.play(record)
		ok(not res.ok and res.run == null and res.n == 0 and res.why == "log", "and nothing played")
	var made := RulesReplay.begin({"seed": 77.0, "changes": {"plays": 5.0, "target_scale": 2}, "moves": []})
	eq(made.to_dict(), Rules.new_run({"plays": 5, "target_scale": 2.0}, 77).to_dict(), "a log's numbers as JSON gives them make the same run")
	eq(RulesReplay.begin({"seed": 77, "moves": []}).to_dict(), Rules.new_run({}, 77).to_dict(), "no changes: the game's own numbers")


func test_a_replay_that_goes_wrong() -> void:
	var ear := played("greedy", {}, 4)
	var n := ear.moves.size()
	var record := log_of(ear, {})
	ok(RulesReplay.play(record).ok, "the log replays")
	# A move the rules refuse stops the replay where it stands.
	var broken := record.duplicate(true)
	broken.moves[10] = ["leave_lab"] if ear.moves[10][0] != "leave_lab" else ["drink"]
	var res := RulesReplay.play(broken)
	ok(not res.ok and res.why == "move" and res.n == 10, "a move that cannot be made stops it: %s at %d" % [res.why, res.n])
	eq(res.run.to_dict(), ear.after[9], "with the run as the moves before it left it")
	ok(RulesReplay.play(broken, 10).ok, "the moves before it replay")
	# Every move made, but not to where the log says the run stood.
	for key: String in ["seed", "score"]:
		var off := record.duplicate(true)
		off.at[key] += 1
		res = RulesReplay.play(off)
		ok(not res.ok and res.why == "drift" and res.n == n, "another %s at the end is drift" % key)
		ok(RulesReplay.play(off, n - 1).ok, "which only a whole replay can tell")
	var blind := record.duplicate(true)
	blind.erase("at")
	ok(RulesReplay.play(blind).why == "drift", "a log that does not say where it stood cannot be held to it")
	# Another seed is another run.
	var other := record.duplicate(true)
	other.seed += 1
	ok(not RulesReplay.play(other).ok, "the same moves on another seed do not replay")
	eq(RulesReplay.play(record, n + 50).n, n, "asked for more moves than there are, all are played")


func test_a_log_from_the_middle() -> void:
	var first := played("persona", {}, 6)
	var cut: int = first.moves.size() / 2
	# The run as it stood at the cut, taken up as a save is, and heard from there.
	var base: Dictionary = first.after[cut - 1]
	var run := Rules.from_json(JSON.stringify(base))
	var ear := Ear.new(run)
	for i in range(cut, first.moves.size()):
		ok(RulesReplay.step(run, first.moves[i]), "move %d is made on the run taken up" % (i + 1))
	eq(run.to_dict(), first.run.to_dict(), "the run taken up ends as the first did")
	eq(ear.moves, first.moves.slice(cut), "and the same moves are heard")
	check_replay(ear, log_of(ear, {}, base), "from the middle")
	# The base is the log's own: a replay does not change it.
	var record := log_of(ear, {}, base)
	var kept := base.duplicate(true)
	RulesReplay.play(record)
	eq(record.base, kept, "a replay leaves the log's base as it was")
