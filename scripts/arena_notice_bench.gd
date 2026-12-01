extends Control
## A bench for the notice (scripts/arena_notice.gd): the sheet over a page that has the ink,
## the flask and the salt on it, with keys that show a notice of each kind. What the notices
## say here is the bench's own, made up to show the sheet; the arena writes its own.
##
## Keys: 1 Hyde's, with four cards. 2 Jekyll's, with one card. 3 Hyde's, with a before and an
## after side by side. 4 a plain note that rings the draught. 5 a plain note with no ring.
## 6 Jekyll's, with five cards over five (the most the sheet takes). 7 a plain note that rings
## the salt, at the page's other side. 8 the card reward, a choice (ArenaReward): 1 to 3 or a
## click on a card take it, Take none, 0 or Esc take none. W switches whether a notice waits for the player
## (ArenaPace.wait_for_me), B whose page it is.
##
## For a screenshot: `tools/shot.sh /abs/out.png res://scenes/arena_notice_bench.tscn`, with
## `--show=<hyde|jekyll|change|ring|plain|most|salt|choice>` for the notice (hyde by default),
## `--hyde` for his page under it, `--ink=<percent>` for how much of the page his ink takes,
## `--plate=<chosen|held>` for the look of a plain note's plate (at rest by default),
## and `--wait=<seconds>` for when the still is taken after the notice is asked for (0.5 by
## default: it has come in).
##
## `--check` asks the notice the questions a still cannot answer, prints a line for each and
## NOTICE CHECK PASS or FAIL, and quits. It needs no window:
##
##   godot --headless --path . res://scenes/arena_notice_bench.tscn -- --check

const SHOWS := {
	KEY_1: "hyde", KEY_2: "jekyll", KEY_3: "change", KEY_4: "ring", KEY_5: "plain", KEY_6: "most",
	KEY_7: "salt", KEY_8: "choice",
}

@onready var _ink: ArenaInk = $Ink
@onready var _means: ArenaMeans = $Means
@onready var _notice: ArenaNotice = $Notice
@onready var _keys: Label = $Keys

var _run: RulesRun
## The card reward's choice, over the notice (its keys are taken before the notice's).
var _reward := ArenaReward.new()
var _jekyll := true
var _said := "-"


func _ready() -> void:
	_jekyll = not Shot.has_arg("hyde")
	_ink.set_ink(float(Shot.arg("ink")) if Shot.has_arg("ink") else 35.0, 50.0, _jekyll)
	_ink.snap_to_stance()
	_notice.lean(not _jekyll)
	_run = Rules.new_run()
	_reward.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_reward)
	_reward.chosen.connect(func(index: int) -> void:
		_said = "the choice took %s" % ("none" if index < 0 else "card %d" % (index + 1))
		_show_keys())
	_means.show_table(RulesView.table(_run), _run.dials)
	_show_keys()
	if Shot.has_arg("check"):
		await _check()
		return
	if Shot.has_arg("shot"):
		_show(Shot.arg("show") if Shot.has_arg("show") else "hyde")
		var looks := {"chosen": MenuPlate.State.CHOSEN, "held": MenuPlate.State.HELD}
		if looks.has(Shot.arg("plate")):
			_notice.plate().pin_state(looks[Shot.arg("plate")])
		await get_tree().create_timer(float(Shot.arg("wait")) if Shot.has_arg("wait") else 0.5).timeout
	Shot.run_if_requested(self)


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not key or not key.pressed or key.echo:
		return
	if SHOWS.has(key.keycode):
		_show(SHOWS[key.keycode])
	elif key.keycode == KEY_W:
		ArenaPace.wait_for_me = not ArenaPace.wait_for_me
		_show_keys()
	elif key.keycode == KEY_B:
		_jekyll = not _jekyll
		_ink.set_ink(35.0, 50.0, _jekyll)
		_notice.lean(not _jekyll)


func _show(which: String) -> void:
	if which == "choice":
		_offer()
		return
	var began := Time.get_ticks_msec()
	await _notice.show_notice(_what(which))
	_said = "'%s' was up for %.2f s" % [which, (Time.get_ticks_msec() - began) / 1000.0]
	_show_keys()


# What each of the bench's notices says.
func _what(which: String) -> Dictionary:
	match which:
		"hyde":
			return {
				"title": "Hyde arrives",
				"lines": ["His four Vices join your deck.", "A Vice scores only while he has the table."],
				"cards": [_root("lamp", true), _root("heart", true), _root("mirror", true), _root("lamp", true)],
				"tone": "hyde",
			}
		"jekyll":
			return {
				"title": "Truth joins your deck",
				"lines": ["It lies in your discards, and comes round with the next shuffle."],
				"cards": [_factor("lock")],
				"tone": "jekyll",
			}
		"change":
			return {
				"title": "He stains a Virtue",
				"lines": ["Reason becomes Madness: his to play, and no longer yours."],
				"cards": [_root("heart", false)],
				"after": [_root("heart", true)],
				"tone": "hyde",
			}
		"ring":
			return {
				"title": "The draught",
				"lines": ["Drink it and Hyde takes the table.", "The first drink brings his four Vices into your deck."],
				"tone": "plain",
				"at": _means.get_global_transform() * ArenaLayout.draught(_means.size),
			}
		"salt":
			return {
				"title": "Salt",
				"lines": ["A dose brings you back to yourself. It is shut while you are yourself."],
				"tone": "plain",
				"at": _means.get_global_transform() * ArenaLayout.salt(_means.size),
			}
		"most":
			return {
				"title": "Five Vices turn back at dawn",
				"lines": ["A first line.", "A second line, which is long enough to say what a third would otherwise have to.", "A third line."],
				"cards": [_root("lamp", true), _root("heart", true), _root("mirror", true), _root("lamp", true), _root("heart", true)],
				"after": [_root("lamp", false), _root("heart", false), _root("mirror", false), _root("lamp", false), _root("heart", false)],
				"tone": "jekyll",
			}
	return {
		"title": "A note in the margin",
		"lines": ["A plain note has no cards and points at nothing."],
	}


# The card reward's choice, offering the first three cards of the run's hand.
func _offer() -> void:
	var table := RulesView.table(_run)
	_reward.offer(_notice, table.hand.slice(0, 3), table.symbols, _run.dials)


func _root(key: String, ink: bool) -> Dictionary:
	return {"id": key.length() + int(ink), "key": key, "ink": ink, "name": RulesConfig.root_name(key, ink), "chips": 15}


func _factor(kind: String) -> Dictionary:
	return {"id": 3, "key": kind, "ink": false, "name": RulesConfig.factor_paper(kind), "chips": 10,
			"text": RulesConfig.factor_text(kind, "jekyll", _run.dials)}


func _show_keys() -> void:
	_keys.text = "1 Hyde's   2 Jekyll's   3 before and after   4 rings the draught   5 plain   6 the most cards   7 rings the salt   8 a choice" \
			+ "\nW waits for me: %s   B page   last: %s" % ["yes" if ArenaPace.wait_for_me else "no", _said]


# ---------- the check ----------

# Sends a press of `code` (or a left click, with KEY_NONE) through the tree's input.
func _send(code: Key) -> void:
	var event: InputEvent
	if code == KEY_NONE:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		click.position = Vector2(20.0, 20.0)
		event = click
	else:
		var key := InputEventKey.new()
		key.keycode = code
		key.pressed = true
		event = key
	Input.parse_input_event(event)
	# The event is handed out on the next frame; the notice then takes OUT to leave.
	await get_tree().process_frame
	await get_tree().process_frame


# Sends a left click at `at`, a point of the page: its press, and its release with `release`.
# The event is the window's, which may be another size than the page.
func _click(at: Vector2, release := false) -> void:
	var in_window := get_viewport().get_final_transform() * at
	for down: bool in ([true, false] if release else [true]):
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.position = in_window
		click.global_position = in_window
		Input.parse_input_event(click)
		await get_tree().process_frame
	await get_tree().process_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _check() -> void:
	var failed := [0] # in an array, so that the lambda counts in this one
	var say := func(ok: bool, what: String) -> void:
		print("  %s  %s" % ["ok  " if ok else "FAIL", what])
		if not ok:
			failed[0] += 1
	var what := _what("jekyll")
	var reached := [0]
	var mark := func() -> void: reached[0] += 1

	# A beat queue as the arena's: beats, then the notice as a choice, then a beat after it.
	var beats := ArenaBeats.new()
	add_child(beats)
	beats.add_wait(5.0)
	beats.add_wait(5.0)
	beats.add_choice(func() -> void: await _notice.show_notice(what))
	beats.add_call(mark)
	beats.run()
	await get_tree().process_frame
	beats.hurry()
	beats.skip()
	# Ten seconds of beats are skipped in a few frames; then the queue is at the notice.
	for i in 120:
		if _notice.showing:
			break
		await get_tree().process_frame
	await _wait(0.1)
	say.call(_notice.showing and reached[0] == 0, "a skipped move stops at the notice")
	say.call(not beats.is_skipping() and not beats.is_hurrying() and not beats.is_locked(),
			"the queue neither hurries nor skips there, and lets input through")
	await _send(KEY_SPACE)
	await _send(KEY_NONE)
	await _wait(0.05)
	say.call(_notice.showing and _notice.modulate.a > 0.0 and reached[0] == 0,
			"a press in its first %.2f s does not dismiss it" % ArenaNotice.DEAF)
	await _wait(ArenaNotice.DEAF)
	for code: Key in ArenaBeats.INERT_KEYS + [KEY_ESCAPE, KEY_P, KEY_1]:
		await _send(code)
	await _wait(ArenaNotice.OUT + 0.1)
	say.call(_notice.showing and reached[0] == 0, "Shift, Tab and other keys do not dismiss it")
	await _wait(2.0)
	say.call(_notice.showing and reached[0] == 0, "it stays while nothing is pressed")
	await _send(KEY_SPACE)
	await _wait(ArenaNotice.OUT + 0.15)
	say.call(not _notice.showing and not _notice.visible and reached[0] == 1,
			"Space dismisses it, and the queue goes on")

	for code: Key in [KEY_ENTER, KEY_NONE]:
		_show("jekyll")
		await _wait(ArenaNotice.DEAF + 0.1)
		say.call(_notice.showing, "it is shown again")
		await _send(code)
		await _wait(ArenaNotice.OUT + 0.15)
		say.call(not _notice.showing, "%s dismisses it" % ("a click" if code == KEY_NONE else "Enter"))

	# A plain note answers as a dialog does, though its button is the plate.
	for code: Key in [KEY_NONE, KEY_SPACE, KEY_ENTER]:
		var name: String = {KEY_NONE: "a click", KEY_SPACE: "Space", KEY_ENTER: "Enter"}[code]
		_show("ring")
		await _wait(0.1)
		say.call(_notice.plate().visible and not _notice.plate().banded,
				"a plain note shows the plate, with no band")
		await _send(code)
		await _wait(0.05)
		say.call(_notice.showing and _notice.modulate.a > 0.0,
				"%s in a note's first %.2f s does not dismiss it" % [name, ArenaNotice.DEAF])
		await _wait(ArenaNotice.DEAF)
		await _send(code)
		say.call(_notice.plate().state() == MenuPlate.State.HELD, "%s shows the plate held" % name)
		_notice.lean(true)
		_notice.lean(false)
		say.call(_notice.plate().state() == MenuPlate.State.HELD,
				"a change of who has the table while it leaves keeps the plate held")
		await _wait(ArenaNotice.OUT + 0.15)
		say.call(not _notice.showing, "%s dismisses a note" % name)
	_show("jekyll")
	await _wait(0.1)
	say.call(not _notice.plate().visible, "a dialog has no plate")
	await _wait(ArenaNotice.DEAF)
	await _send(KEY_SPACE)
	await _wait(ArenaNotice.OUT + 0.15)

	ArenaPace.wait_for_me = false
	var began := Time.get_ticks_msec()
	_show("hyde")
	await _wait(ArenaNotice.HOLD - 0.2)
	var still_up := _notice.showing
	await _notice.dismissed
	var took := (Time.get_ticks_msec() - began) / 1000.0
	say.call(still_up and took < ArenaNotice.HOLD + ArenaNotice.OUT + 0.3,
			"with wait_for_me off it leaves by itself (%.2f s)" % took)
	ArenaPace.wait_for_me = true

	ArenaNotice.pass_at_once = true
	began = Time.get_ticks_msec()
	await _notice.show_notice(what)
	say.call(not _notice.showing and Time.get_ticks_msec() - began < 20, "with pass_at_once on it returns at once")
	ArenaNotice.pass_at_once = false

	await _check_choice(say)

	print("NOTICE CHECK %s" % ("PASS" if failed[0] == 0 else "FAIL (%d)" % failed[0]))
	get_tree().quit(0 if failed[0] == 0 else 1)


# The card reward's choice: what takes a card, what takes none, and what does nothing.
func _check_choice(say: Callable) -> void:
	var got := [null]
	# Where the cards lie on the sheet when the choice is made: the leaving sheet still holds them.
	var at_pick := []
	var take := func(index: int) -> void:
		got[0] = index
		at_pick.assign(_notice.shown_cards().map(func(card: ArenaCard) -> Rect2: return card.get_global_rect()))
	_reward.chosen.connect(take)
	var answers := [
		[KEY_2, 1, "2 takes the second card"], [KEY_3, 2, "3 takes the third"],
		[KEY_0, -1, "0 takes none"], [KEY_ESCAPE, -1, "Esc takes none"],
		[KEY_NONE, 0, "a click on the first card takes it"],
		[KEY_F1, -1, "a click on Take none takes none"],
	]
	for i in answers.size():
		var answer: Array = answers[i]
		got[0] = null
		_offer()
		await get_tree().process_frame
		var cards := _notice.shown_cards()
		say.call(_notice.is_choice() and _reward.waiting and cards.size() == 3, "the choice is shown, with three cards")
		var card_at: Vector2 = cards[0].get_global_rect().get_center()
		if i == 0:
			say.call(_notice._button.visible and not _notice.plate().visible
					and _notice._button.text == Text.say("notices.reward.none")
					and _notice._hint.text == Text.say("notices.reward.hint"),
					"its button is Take none, with its own hint")
			await _send(KEY_1)
			await _click(card_at, true)
			await _click(_notice.button_rect().get_center(), true)
			await _wait(0.05)
			say.call(_reward.waiting and got[0] == null, "no press takes a card in its first %.2f s" % ArenaNotice.DEAF)
		await _wait(ArenaNotice.DEAF + 0.05)
		if i == 0:
			await _click(Vector2(20.0, 20.0), true)
			await _click(_notice.sheet_rect().position + Vector2(40.0, 40.0), true)
			await _send(KEY_SPACE)
			await _send(KEY_ENTER)
			await _send(KEY_P)
			await _wait(ArenaNotice.OUT + 0.1)
			say.call(_reward.waiting and _notice.showing and got[0] == null,
					"a click elsewhere, Space, Enter and other keys do nothing")
			_reward._process(0.0)
			var under := _notice.card_at(card_at)
			_notice.lift(0)
			var lifted := cards[0].get_global_rect()
			_notice.lift(-1)
			say.call(under == 0 and is_equal_approx(cards[0].get_global_rect().position.y - lifted.position.y, ArenaNotice.LIFT),
					"the card under the pointer is found, and lifts %d px" % int(ArenaNotice.LIFT))
		match int(answer[0]):
			KEY_NONE:
				await _click(card_at)
			KEY_F1:
				await _click(_notice.button_rect().get_center(), true)
			_:
				await _send(answer[0])
		say.call(got[0] == answer[1] and not _reward.waiting, answer[2])
		say.call(_reward.laid.size() == 3 and _reward.laid == at_pick, "it gives where each card lay on the sheet, to travel from")
		await _wait(ArenaNotice.OUT + 0.15)
		say.call(not _notice.showing, "and the sheet leaves")

	ArenaPace.wait_for_me = false
	got[0] = null
	_offer()
	await _wait(ArenaNotice.HOLD + ArenaNotice.OUT + 0.4)
	say.call(_notice.showing and _reward.waiting and got[0] == null, "with wait_for_me off a choice still waits")
	ArenaNotice.pass_at_once = true
	await _send(KEY_1)
	say.call(got[0] == 0, "and 1 takes the first card")
	await _wait(ArenaNotice.OUT + 0.15)
	_offer()
	await get_tree().process_frame
	say.call(_notice.is_choice(), "with pass_at_once on a choice is still shown")
	_reward.pick(-1)
	await _wait(ArenaNotice.OUT + 0.15)
	ArenaNotice.pass_at_once = false
	ArenaPace.wait_for_me = true
	_reward.chosen.disconnect(take)
