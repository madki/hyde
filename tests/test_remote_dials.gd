extends "res://tests/case.gd"
## Rule changes from the server: a good text is taken, a wrong one leaves the game's numbers,
## and a run made at either end of every limit plays a round.

const NONE := {"ok": false, "id": "", "changes": {}, "send": true}


# The server's answer as text. Whole numbers are read back as floats, as from the server.
func _text(changes: Variant, id: Variant = "2026-12-02a", send: Variant = true) -> String:
	return JSON.stringify({"id": id, "changes": changes, "send": send})


func test_a_good_text_gives_its_id_changes_and_send() -> void:
	var got := RemoteDials.read('{"id": "2026-12-02a", "changes": {"target_scale": 0.9, "salt_start": 5}, "send": true}')
	eq(got, {"ok": true, "id": "2026-12-02a", "changes": {"target_scale": 0.9, "salt_start": 5}, "send": true}, "a good text")
	eq(typeof(got.changes.salt_start), TYPE_INT, "a whole number is an int")
	eq(RemoteDials.read('{"id": "", "changes": {}, "send": true}'), {"ok": true, "id": "", "changes": {}, "send": true}, "no changes")
	eq(RemoteDials.read('{"id": "a", "changes": {"salt_rise": 2.0}, "send": false}'), {"ok": true, "id": "a", "changes": {"salt_rise": 2}, "send": false}, "send is false when the text says so")
	eq(RemoteDials.read('{"id": "a", "changes": {}}').send, true, "send is true when the text leaves it out")
	eq(RemoteDials.read('{"id": "a", "changes": {}, "send": 0}').send, true, "and when it is not true or false")
	eq(RemoteDials.read('{"id": "a", "changes": {"target_scale": 1}}').changes, {"target_scale": 1.0}, "a scale stays a fraction")
	eq(RemoteDials.read(_text({}, "x".repeat(40))).ok, true, "an id of 40 characters")
	var padded := '{"id": "a", "changes": {}}'
	padded += " ".repeat(RemoteDials.MAX_TEXT - padded.length())
	eq(RemoteDials.read(padded).ok, true, "a text of the longest length")


func test_the_table_names_numbers_of_the_rules() -> void:
	var own := RulesDials.new().to_dict()
	for name: String in RemoteDials.LIMITS:
		var limits: Array = RemoteDials.LIMITS[name]
		ok(own.has(name), "%s is a number of the rules" % name)
		eq([typeof(limits[0]), typeof(limits[1])], [typeof(own.get(name)), typeof(own.get(name))], "%s: its limits are of its kind" % name)
		ok(limits[0] <= own.get(name) and own.get(name) <= limits[1], "%s: the game's own value is inside its limits" % name)


func test_a_wrong_text_gives_no_changes() -> void:
	var wrong := {
		"an empty text": "",
		"a text that is not JSON": "<html>502</html>",
		"a text cut short": '{"id": "a", "changes": {"salt_start": 5',
		"a list": "[1, 2]",
		"a number": "7",
		"a string": '"changes"',
		"null": "null",
		"no id": '{"changes": {}, "send": true}',
		"an id that is a number": _text({}, 7),
		"an id that is null": _text({}, null),
		"an id of 41 characters": _text({}, "x".repeat(41)),
		"no changes": '{"id": "a", "send": true}',
		"changes that are a list": _text([]),
		"changes that are a number": _text(1),
		"changes that are null": _text(null),
		"an unknown name": _text({"no_such_number": 1}),
		"a number that is the game's but not in the table": _text({"hand_size": 9}),
		"another of them": _text({"round_pay": 4}),
		"a value that is a string": _text({"salt_start": "5"}),
		"a value that is true": _text({"salt_start": true}),
		"a value that is null": _text({"salt_start": null}),
		"a value that is a list": _text({"salt_start": [5]}),
		"a fraction for a whole number": _text({"salt_start": 2.5}),
		"one wrong among the good": _text({"target_scale": 0.9, "salt_price": 9, "salt_rise": 1}),
	}
	for name: String in RemoteDials.LIMITS:
		var limits: Array = RemoteDials.LIMITS[name]
		var step: float = 1.0 if limits[0] is int else 0.01
		wrong["%s under its least" % name] = _text({name: limits[0] - step})
		wrong["%s over its most" % name] = _text({name: limits[1] + step})
		wrong["%s below nothing" % name] = _text({name: -1})
	for label: String in wrong:
		eq(RemoteDials.read(wrong[label]), NONE, label)
	var long := _text({"target_scale": 0.9})
	long += " ".repeat(RemoteDials.MAX_TEXT + 1 - long.length())
	eq(RemoteDials.read(long), NONE, "a text one character too long")
	eq(RemoteDials.read(_text({"salt_price": 9}, "a", false)), {"ok": false, "id": "", "changes": {}, "send": false}, "a wrong text that says not to send is still heard on that")
	# The game's numbers stand: a run made from a wrong text is the game's own.
	var run := Rules.new_run(RemoteDials.read(_text({"salt_start": 99})).changes, 1)
	eq(run.dials.to_dict(), RulesDials.new().to_dict(), "a run made from a wrong text plays by the game's numbers")


func test_a_run_at_the_least_and_the_most_of_every_row_plays_a_round() -> void:
	var own := RulesDials.new().to_dict()
	var all := [{}, {}]
	for name: String in RemoteDials.LIMITS:
		for i in 2:
			var value: Variant = RemoteDials.LIMITS[name][i]
			all[i][name] = value
			_plays_a_round({name: value}, own, "%s at %s" % [name, value])
	_plays_a_round(all[0], own, "every row at its least")
	_plays_a_round(all[1], own, "every row at its most")


# Reads the changes from a text, makes a run with them and plays its first round to the end.
func _plays_a_round(changes: Dictionary, own: Dictionary, label: String) -> void:
	var got := RemoteDials.read(_text(changes))
	eq(got.changes, changes, label + ": read as given")
	var run := Rules.new_run(got.changes, 1)
	var want := own.duplicate()
	want.merge(changes, true)
	eq(run.dials.to_dict(), want, label + ": the run has the numbers")
	eq(run.salt, want.salt_start, label + ": and begins with that salt")
	var moves := 0
	while run.phase == "play" and moves < 40:
		moves += 1
		var top := Rules.best(run)
		var res: Dictionary
		if not top.is_empty():
			res = Rules.play(run, top.ids)
		elif Rules.can_pass(run).ok:
			res = Rules.pass_play(run)
		else:
			res = Rules.discard(run, [run.hand[0]])
		if not res.ok:
			break
	ok(run.phase != "play", "%s: the round is played out (in %d moves, phase %s)" % [label, moves, run.phase])
	ok(Rules.from_json(Rules.to_json(run)) != null, label + ": and the run can be saved and taken up")
