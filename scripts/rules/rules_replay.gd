class_name RulesReplay
## Plays a run again from its log: the seed, the numbers it was made with and its moves in
## order. The rules are seeded, so that is the same run, move for move.
##
## A log is a Dictionary, as it is read from JSON (a whole number may be a float there):
##
## - `seed`: the seed the run began with (RulesRun.seed0).
## - `changes`: the numbers of RulesDials the run was made with, {} for none.
## - `base`: null, or a run as plain data (RulesRun.to_dict) for a log that begins in the
##   middle of a run. The moves are then the ones made from there.
## - `moves`: each an array, the name of the Rules function, then its arguments after the
##   run, as the run's listener hears them (RulesRun.heard): ["play", [12, 15, 3]],
##   ["drink"], ["continue_result", null], ["buy_card", 1], ["alley_habit", "lamp"].
## - `at`: where the run stood after the last move: {seed, score, ...}, the generator's
##   state and the round's score. A replay of every move that does not come to these has
##   drifted.

# How each move is made: what follows its name. "" nothing, "ids" an array of card ids,
# "n" a whole number, "s" a text, "pick" a whole number or null.
const MOVES := {
	"play": "ids",
	"discard": "ids",
	"drink": "",
	"take_salt": "",
	"pass_play": "",
	"give_up": "",
	"continue_result": "pick",
	"alley_habit": "s",
	"alley_instrument": "s",
	"alley_salt": "",
	"alley_leave": "",
	"buy_card": "n",
	"buy_instrument": "n",
	"drop_instrument": "s",
	"buy_salt": "",
	"strike": "n",
	"leave_lab": "",
}


## The run a log starts from: a new run of its seed and changes, or the run of its `base`.
## Null when the log cannot be read: not a log, no moves, a base that is not a run, or
## changes the rules cannot use (a run made without them would be another run).
static func begin(record: Variant) -> RulesRun:
	if not record is Dictionary or not record.get("moves") is Array:
		return null
	var base: Variant = record.get("base")
	if base != null:
		if not base is Dictionary:
			return null
		var data: Variant = Rules._whole_numbers(base.duplicate(true))
		return RulesRun.from_dict(data) if RulesRun.is_run_data(data) else null
	var changes: Variant = record.get("changes", {})
	if not _is_whole(record.get("seed")) or not changes is Dictionary:
		return null
	if not RulesDials.problems(changes).is_empty():
		return null
	# A whole number is given as a whole number, as the game gives it.
	var own := RulesDials.new().to_dict()
	var numbers := {}
	for k: String in changes:
		numbers[k] = int(changes[k]) if own[k] is int else float(changes[k])
	return Rules.new_run(numbers, int(record.seed))


## Makes one move of a log on the run. False, and the run is as it was, for a name that is
## not a move, arguments of the wrong kind, or a move the rules refuse.
static func step(run: RulesRun, entry: Variant) -> bool:
	if run == null or not entry is Array or entry.is_empty() or not entry[0] is String:
		return false
	var kind: Variant = MOVES.get(entry[0])
	if kind == null or entry.size() != (1 if kind == "" else 2):
		return false
	var arg: Variant = entry[1] if entry.size() > 1 else null
	match kind:
		"ids":
			if not arg is Array:
				return false
			var ids: Array = []
			for id: Variant in arg:
				if not _is_whole(id):
					return false
				ids.append(int(id))
			arg = ids
		"n":
			if not _is_whole(arg):
				return false
			arg = int(arg)
		"pick":
			if arg != null and not _is_whole(arg):
				return false
			if arg != null:
				arg = int(arg)
		"s":
			if not arg is String:
				return false
	var res: Dictionary
	match entry[0]:
		"play": res = Rules.play(run, arg)
		"discard": res = Rules.discard(run, arg)
		"drink": res = Rules.drink(run)
		"take_salt": res = Rules.take_salt(run)
		"pass_play": res = Rules.pass_play(run)
		"give_up": res = Rules.give_up(run)
		"continue_result": res = Rules.continue_result(run, arg)
		"alley_habit": res = Rules.alley_habit(run, arg)
		"alley_instrument": res = Rules.alley_instrument(run, arg)
		"alley_salt": res = Rules.alley_salt(run)
		"alley_leave": res = Rules.alley_leave(run)
		"buy_card": res = Rules.buy_card(run, arg)
		"buy_instrument": res = Rules.buy_instrument(run, arg)
		"drop_instrument": res = Rules.drop_instrument(run, arg)
		"buy_salt": res = Rules.buy_salt(run)
		"strike": res = Rules.strike(run, arg)
		"leave_lab": res = Rules.leave_lab(run)
		_: return false
	return res.get("ok", false)


## Plays a log's first `upto` moves, or all of them (`upto` less than 0, or more than there
## are). Returns {run, n, ok, why}: the run as it then stands (null when the log cannot be
## read), the count of moves made, and whether all went well. `why` says what did not, for
## the developer: "log" (begin could not read it), "move" (move number n + 1 could not be
## made: the run stands as it was before it), or "drift" (every move was made, but the run
## did not come to the seed and the score of the log's `at`). With fewer than all the moves
## played there is nothing to hold the run against, and `ok` says only that they were made.
static func play(record: Variant, upto: int = -1) -> Dictionary:
	var run := begin(record)
	if run == null:
		return {"run": null, "n": 0, "ok": false, "why": "log"}
	var moves: Array = record.moves
	var count := moves.size() if upto < 0 else mini(upto, moves.size())
	for i in count:
		if not step(run, moves[i]):
			return {"run": run, "n": i, "ok": false, "why": "move"}
	if count == moves.size():
		var at: Variant = record.get("at")
		if not at is Dictionary or not _is_whole(at.get("seed")) or not _is_whole(at.get("score")) \
				or run.seed != int(at.seed) or run.score != int(at.score):
			return {"run": run, "n": count, "ok": false, "why": "drift"}
	return {"run": run, "n": count, "ok": true, "why": ""}


# Whether this is a whole number, as an int or as JSON gives it.
static func _is_whole(value: Variant) -> bool:
	if value is int:
		return true
	return value is float and value == floor(value) and absf(value) < 9.0e15
