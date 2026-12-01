class_name ArenaReward
extends Control
## The reward after a round won as Jekyll: a choice on Jekyll's sheet (ArenaNotice, shown as
## a `choice`), with its title, its line, the three cards, "Take none" and the keys' hint.
## The table under the sheet is shaded and takes nothing.
##
## The card under the pointer lifts (ArenaNotice.lift) and comes to the front; once the
## pointer has rested on it (ArenaViews.REST seconds, still) it has its note, the hand's
## (ArenaCardNote): what it is and what it is worth now. The note lies beside the card, over
## its neighbours if it must, never over the card itself or "Take none". With `--shot`,
## `--reward_note=<place>` (from 0) lifts that card and holds its note open, for the still.
##
## A left click on a card, or 1 to 3, takes it; "Take none", 0 or Esc takes none. A click
## elsewhere, Space, Enter and every other key do nothing, and nothing counts until the sheet
## takes presses (ArenaNotice.can_press). It waits however the player's pace is set.
##
## It only asks: `offer` the faces of the cards (RulesView.offer_entry) with the gauges and
## dials for their notes, and await `chosen`, which gives the place of the card taken, or -1
## for none. When it is sent the sheet is leaving, and `laid` holds where each card lay on it
## (its rect, in the page's coordinates), for the card taken to travel from there.

signal chosen(index: int)

## The gap between the note and the card it is of, "Take none" and the page's edges.
const NOTE_GAP := 8.0

## True while the player is choosing.
var waiting := false
## True while a notice, the help book or the piles' view lies over the page (ArenaViews):
## no note opens, and one that is open closes. The choice's own sheet does not count.
var covered := false:
	set(value):
		covered = value
		if _covered():
			_note_wait = -1
			_close_note()
## Where each card lay on the sheet when the choice was made, in the page's coordinates.
var laid: Array[Rect2] = []

var _notice: ArenaNotice
var _count := 0
var _shown := -1
## For the notes: each card's face (RulesView.entry) in the cards' order, the gauges of
## RulesView.table().symbols, and the run's dials.
var _entries: Array = []
var _symbols: Dictionary = {}
var _dials: RulesDials
var _note := ArenaCardNote.new()
## The place of the card whose note is open, the card the pointer rests on, and for how
## much longer it must rest before the note opens.
var _noted := -1
var _note_wait := -1
var _note_left := 0.0
var _note_point := Vector2.INF
## The place of the card whose note `--reward_note` holds open, or -1.
var _forced_note := int(Shot.arg("reward_note")) if Shot.has_arg("shot") and Shot.has_arg("reward_note") else -1


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_note.visible = false
	add_child(_note)
	set_process(false)


## Offers the cards whose faces are `entries` (RulesView.offer_entry) on `notice`'s sheet. For
## their notes: `symbols` (RulesView.table().symbols) and the run's dials. If another notice
## is up the choice comes after it.
func offer(notice: ArenaNotice, entries: Array, symbols: Dictionary = {}, dials: RulesDials = null) -> void:
	_notice = notice
	if not _notice.button_pressed.is_connected(_on_none_pressed):
		_notice.button_pressed.connect(_on_none_pressed)
	_entries = entries
	_symbols = symbols
	_dials = dials
	_count = entries.size()
	_shown = -1
	laid.clear()
	_close_note()
	_note_wait = -1
	while _notice.showing:
		await _notice.dismissed
	waiting = true
	set_process(true)
	_notice.show_notice({
		"title": Text.say("notices.reward.title"),
		"lines": [Text.say("notices.reward.line")],
		"cards": entries,
		"tone": "jekyll",
		"choice": true,
		"button": Text.say("notices.reward.none"),
		"hint": Text.say("notices.reward.hint"),
	})


## Takes the card at `index`, or none with -1. False if it cannot be taken.
func pick(index: int) -> bool:
	if not waiting or index >= _count:
		return false
	waiting = false
	set_process(false)
	_close_note()
	_note_wait = -1
	laid.clear()
	if _notice.showing:
		for card: ArenaCard in _notice.shown_cards():
			laid.append(card.get_global_rect())
		_notice.dismiss()
	chosen.emit(index)
	return true


func _process(delta: float) -> void:
	if _notice == null or not _notice.is_choice():
		return
	if _forced_note >= 0 and _forced_note < _count:
		_show(_forced_note)
		_open_note(_forced_note)
		_place_note()
		return
	var under := _notice.card_at(get_global_mouse_position())
	_show(under)
	_follow_note(under, delta)
	_place_note()


# Lifts the card at `index` (-1: none), with a sound when one is newly lifted.
func _show(index: int) -> void:
	if index == _shown:
		return
	if index >= 0:
		Sfx.play("hover_j", Sfx.vary(), 0.35)
	_shown = index
	_notice.lift(index)


# Runs before the notice's own: the keys and the clicks that answer the choice are taken here;
# the notice takes the rest, so that nothing reaches the table.
func _input(event: InputEvent) -> void:
	if not waiting or _notice == null or not _notice.is_choice():
		return
	var button := event as InputEventMouseButton
	var key := event as InputEventKey
	var index := -2
	if button and button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
		var under := _notice.card_at(button.position)
		if under >= 0:
			index = under
	elif key and key.pressed and not key.echo:
		if key.keycode >= KEY_1 and key.keycode <= KEY_3:
			index = key.keycode - KEY_1
		elif key.keycode in [KEY_0, KEY_ESCAPE]:
			index = -1
	if index == -2:
		return
	get_viewport().set_input_as_handled()
	if _notice.can_press():
		_pick_by_player(index)


func _on_none_pressed() -> void:
	if waiting:
		_pick_by_player(-1)


# The player picks: `pick`, with the button's sound, or refused when there is no such card.
func _pick_by_player(index: int) -> void:
	Sfx.play("button" if pick(index) else "refuse")


# True while something other than the choice's own sheet lies over the page.
func _covered() -> bool:
	return covered and not (waiting and _notice != null and _notice.is_choice())


# Each frame: the note of the card under the pointer opens once the pointer has rested on it,
# and closes when the pointer leaves it or the page is covered. None opens while the player's
# Hover notes switch is off.
func _follow_note(under: int, delta: float) -> void:
	var point := get_global_mouse_position()
	if under < 0 or _covered() or not Settings.hover_notes:
		_note_wait = -1
		_close_note()
	elif under != _noted:
		_close_note()
		if under != _note_wait or point.distance_squared_to(_note_point) > 0.25:
			_note_wait = under
			_note_left = ArenaViews.REST
		_note_left -= delta
		if _note_left <= 0.0:
			_open_note(under)
	_note_point = point


func _open_note(index: int) -> void:
	if index == _noted:
		return
	if index >= _entries.size() or _dials == null or not Settings.hover_notes:
		_close_note()
		return
	_noted = index
	# A reward follows a round won as Jekyll.
	_note.show_card(_entries[index], _symbols, _dials, "jekyll")
	move_child(_note, -1)
	_note.visible = true


func _close_note() -> void:
	_noted = -1
	_note.visible = false


# Beside the card it is of, its top level with the card's, raised clear of "Take none" if it
# would cover it, and kept on the page. A side where it covers no other card is taken first;
# else the side with more room, over the card's neighbours. Never over the card itself.
func _place_note() -> void:
	if _noted < 0 or _notice == null or _noted >= _notice.shown_cards().size():
		return
	var to_here := get_global_transform().affine_inverse()
	var cards := _notice.shown_cards()
	var card := to_here * cards[_noted].get_global_rect()
	var row := card
	for other: ArenaCard in cards:
		row = row.merge(to_here * other.get_global_rect())
	var none := (to_here * _notice.button_rect()).grow(NOTE_GAP)
	var extent := _note.size
	var sides: Array[Vector2] = [
		Vector2(card.end.x + NOTE_GAP, card.position.y),
		Vector2(card.position.x - NOTE_GAP - extent.x, card.position.y),
	]
	if size.x - card.end.x < card.position.x:
		sides.reverse()
	var fits: Array[Vector2] = []
	for at in sides:
		var spot := Rect2(_on_page(at, extent), extent)
		if spot.intersects(none):
			spot.position.y = none.position.y - extent.y
		if spot.position.y >= NOTE_GAP and not spot.intersects(card.grow(-1.0)):
			fits.append(spot.position)
	var best := fits[0] if not fits.is_empty() else _on_page(sides[0], extent)
	for at in fits:
		if not Rect2(at, extent).intersects(row.grow(-1.0)):
			best = at
			break
	_note.position = best


# `at` moved as little as it must for a note of `extent` to lie inside the page's edges.
func _on_page(at: Vector2, extent: Vector2) -> Vector2:
	return Vector2(clampf(at.x, NOTE_GAP, maxf(NOTE_GAP, size.x - extent.x - NOTE_GAP)),
			clampf(at.y, NOTE_GAP, maxf(NOTE_GAP, size.y - NOTE_GAP - extent.y)))
