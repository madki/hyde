class_name ArenaNotice
extends Control
## The notice: a sheet laid over the table that says what has just happened, and stays until
## the player acknowledges it. The table under it is shaded and takes no click, key or hover
## meanwhile.
##
## Add one ArenaNotice to the page, above the layer cards travel on; it fills the page and is
## hidden until asked. Then, from a beat that waits for the player (ArenaBeats.add_choice,
## which stops hurrying and skipping before it and lets input through):
##
##   beats.add_choice(func() -> void:
##       await notice.show_notice({
##           "title": "Hyde arrives",
##           "lines": ["His four Roots join your deck."],
##           "cards": [data, data, data, data],
##           "tone": "hyde",
##       }))
##
## `show_notice` returns when the notice has been dismissed and has left. (It is not named
## `show`: every Control has a `show()` already, which only makes it visible.) Every key of
## the dictionary may be left out:
##
## - `title` (String): one line at 26 px.
## - `lines` (Array of String): up to MOST_LINES lines at 17 px under it. Each may wrap.
## - `cards` (Array of Dictionary): up to MOST_CARDS cards in a row, each the data a travelling
##   card is made from (ArenaTravel.make_card, ArenaTable.card_data): {id, key, ink, name,
##   chips, text}. They are the notice's own copies, laid at CARD_SCALE.
## - `after` (Array of Dictionary): a second row of the same, for a 'before' (`cards`) and an
##   'after' with an arrow from one to the other. It lies beside the first row while both fit
##   the page, else under it, with both rows laid smaller if they must be.
## - `tone` (String): "hyde" (his ink and light, a blot of ink behind the cards), "jekyll"
##   (lamp light on clean paper) or "plain" (a note in the journal's margin, in chalk on its
##   dark paper; the default). A plain note's button is the plate (MenuPlate) with no band,
##   and its hint is in MenuStyle's hint style; neither leans nor takes anyone's light.
## - `at` (Rect2): a part of the page, in the page's coordinates (`node.get_global_rect()`).
##   It is left unshaded with a ring round it, the sheet moves aside so as not to cover it, and
##   a line runs from the sheet to the ring. Meant for a plain note; it works with any tone.
## - `choice` (bool): the player must pick, and something else answers (ArenaReward). The
##   cards take the pointer (`card_at`, and `lift` to show the one under it), the button is not
##   filled (none is the one to press first) and sends `button_pressed`, and neither a click
##   elsewhere, Space nor Enter dismisses it. It never leaves by itself: `dismiss` ends it.
##   It is shown even with `pass_at_once` on, since whatever answers it must still answer.
## - `button` (String): the button's word, in place of "Continue".
## - `hint` (String): the words under the button, in place of "click or press Space".
## - `skip` (bool): a Skip tag (CornerTags.Tag) lies right of the button. A click on it, or
##   Esc, dismisses the notice as any press does, and `skipped` is then true: whoever showed
##   it shows no more of its kind (ArenaFirsts). Not for a `choice`.
##
## While a notice is shown `showing` is true. After it, `centres` still holds where the middle
## of each card lay, in the page's coordinates (the `cards` first, then the `after`), for a
## card that is then to travel from there; `dismissed` is sent when it has left.
## `shown_cards()` gives the card nodes on the sheet while it is shown (the `cards` first, then
## the `after`), for a moment to play on; they are freed when it leaves.
##
## It comes in over IN seconds with the 'paper' sound. Presses do nothing until it has been
## drawn and for DEAF seconds after, so that a click which was hurrying the move before it
## cannot dismiss it, however long its first frame takes. `shown_for` is how long the last
## notice was there to be read. A left
## click anywhere (the button is there to say so, and shows itself pressed), Space or Enter
## dismiss it; Shift and Tab
## (ArenaBeats.INERT_KEYS) and every other key do not. It leaves in OUT seconds.
##
## With ArenaPace.wait_for_me off it holds HOLD seconds and leaves by itself (a press still
## dismisses it sooner). With `pass_at_once` on, `show_notice` shows nothing and returns at
## once: the command line's bench sets it, so that a run with no player is not held.

## The notice has been dismissed and has left.
signal dismissed
## The button of a `choice` was pressed, once presses count (`can_press`).
signal button_pressed

## The sheet's width when its cards need no more, and the room inside its edge.
const WIDTH := 640.0
const PAD := 28.0
## The least room kept between the sheet and the page's edge.
const PAGE_MARGIN := 24.0
const TITLE_SIZE := 26
const LINE_SIZE := 17
const HINT_SIZE := 13
const MOST_LINES := 3
const MOST_CARDS := 5
## How large the cards are laid, the room between two of a row, and the room between the two
## rows: for the arrow when they lie side by side, and when one lies under the other.
const CARD_SCALE := ArenaStage.REWARD_SCALE
const CARD_GAP := 14.0
const ARROW_ROOM := 64.0
const ARROW_ROOM_UNDER := 30.0
## No card is laid smaller than this, however many there are.
const LEAST_SCALE := 0.6
const BUTTON := Vector2(168.0, 40.0)
## Between two lines, and after the last one before what follows.
const LINE_GAP := 8.0
const LAST_LINE_GAP := 4.0
## A plain note's plate: its width, and the room between the lines and it.
const PLATE_WIDTH := 230.0
const PLATE_ROOM := 16.0
## The times, in seconds: to come in, to leave, how long presses do nothing after it has first
## been drawn, and how long it holds when it leaves by itself.
const IN := 0.2
const OUT := 0.15
const DEAF := 0.35
const HOLD := 1.6
## How far under its place the sheet starts when it comes in, in pixels.
const RISE := 10.0
## How far a choice's card under the pointer is lifted, in pixels.
const LIFT := 8.0
const SHADE := Color(Palette.NIGHT_1, 0.78)
## The ring round `at`: how far outside the rect it runs, its width, and its colour (whatever
## the tone; the line from the sheet to it is the same).
const RING_GROW := 8.0
const RING_WIDTH := 3.0
const RING := Palette.CHALK
const DISMISS_KEYS: Array[Key] = [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]
## Each tone's colours: the sheet's fill and edge, the title, the lines, the hint under the
## button, the button's fill (clear: the tone has the plate instead), and the arrow between two
## rows of cards.
const TONES := {
	"hyde": {
		"fill": Palette.INK_DEEP, "edge": Palette.HYDE_DEEP, "title": Palette.HYDE,
		"words": Palette.CHALK, "faint": Palette.CHALK_2, "button": Palette.HYDE,
		"arrow": Palette.HYDE,
	},
	"jekyll": {
		"fill": Palette.PAGE_DARK, "edge": Palette.JEKYLL_DEEP, "title": Palette.JEKYLL,
		"words": Palette.CHALK, "faint": Palette.CHALK_2, "button": Palette.JEKYLL,
		"arrow": Palette.JEKYLL,
	},
	"plain": {
		"fill": Palette.PAGE, "edge": Palette.PAGE_LIGHT, "title": Palette.CHALK,
		"words": Palette.CHALK, "faint": Palette.CHALK_2, "button": Color.TRANSPARENT,
		"arrow": Palette.CHALK_2,
	},
}

## On: `show_notice` shows nothing and returns at once. For a run with no player (the bench).
static var pass_at_once := false

## True from the call of `show_notice` until the notice has left.
var showing := false
## Where the middle of each card of the last notice lay, in the page's coordinates.
var centres: Array[Vector2] = []
## How long the last notice was on the page, in seconds, from the frame after it was first
## drawn until it was dismissed: 0 while one is shown, and for one that was never drawn.
var shown_for := 0.0
## True when the last notice was dismissed by its Skip tag or Esc (`skip`).
var skipped := false

var _what: Dictionary = {}
var _tone: Dictionary = TONES.plain
var _tone_name := "plain"
## The sheet's shadow, and the sheet inside it, which keeps the blot inside its edge.
var _holder := Control.new()
var _sheet := Control.new()
var _title := Label.new()
var _lines: Array[Label] = []
var _cards: Array[ArenaCard] = []
var _after: Array[ArenaCard] = []
var _button := ChalkButton.new()
## A plain note's button in the chalk button's place.
var _plate := MenuPlate.new()
## The Skip tag of a notice with `skip`; hidden on every other.
var _skip := CornerTags.Tag.new("notices.notice.skip")
## True while Hyde has the table: the chalk button leans (`lean`).
var _leaning := false
var _hint := Label.new()
var _heavy := FontVariation.new()
var _light := FontVariation.new()
## Where the sheet lies at rest, on this layer, and the part of the page ringed (no area: none).
var _rest := Rect2()
var _ring := Rect2()
## The box the cards lie in, on the sheet, and the arrow from the first row to the second.
var _cards_box := Rect2()
var _arrow := PackedVector2Array()
## When the notice shown was first on the page, in ticks (ms): -1 until then. It is taken on
## the frame after the sheet's first drawing, when that frame, however long, is over.
var _began := -1
var _drawn := false
var _leaving := false
## True while the notice shown is a `choice`; the place of its card lifted, or -1; and where
## each of its cards lies before it is lifted, on the sheet.
var _choice := false
var _lifted := -1
var _laid: Array[Vector2] = []
var _move: Tween
var _leave_alone: Tween


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_heavy.base_font = ThemeDB.fallback_font
	_heavy.variation_embolden = 0.9
	_light.base_font = ThemeDB.fallback_font
	_light.variation_embolden = 0.4
	_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_holder.draw.connect(_draw_shadow)
	add_child(_holder)
	_sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.clip_contents = true
	_sheet.draw.connect(_draw_sheet)
	_holder.add_child(_sheet)
	_title.add_theme_font_override("font", _heavy)
	_title.add_theme_font_size_override("font_size", TITLE_SIZE)
	_hint.text = Text.say("notices.notice.hint")
	_hint.add_theme_font_override("font", _light)
	_hint.add_theme_font_size_override("font_size", HINT_SIZE)
	for label: Label in [_title, _hint]:
		_dress_label(label)
		_sheet.add_child(label)
	_button.text = Text.say("notices.notice.continue")
	_button.add_theme_font_size_override("font_size", LINE_SIZE)
	_button.focus_mode = Control.FOCUS_NONE
	_button.pressed.connect(func() -> void:
		if _choice and can_press():
			button_pressed.emit())
	_sheet.add_child(_button)
	# The plate shows the press; the notice takes every press itself (`_input`), so the plate
	# takes no focus and never presses on its own.
	_plate.text = Text.say("notices.notice.continue")
	_plate.banded = false
	_plate.focus_mode = Control.FOCUS_NONE
	_sheet.add_child(_plate)
	# The tag lights under the pointer by itself; its press too is the notice's to take.
	_skip.visible = false
	_sheet.add_child(_skip)


func _ready() -> void:
	resized.connect(_lay_out)
	set_process(false)


func _process(_delta: float) -> void:
	if _drawn:
		_began = Time.get_ticks_msec()
		set_process(false)


## Shows the notice `what` describes (see the top of this script) and returns when the player
## has dismissed it and it has left. Await it. Called while another notice is shown, it waits
## for that one first.
func show_notice(what: Dictionary) -> void:
	if pass_at_once and not what.get("choice", false):
		return
	while showing:
		await dismissed
	showing = true
	_leaving = false
	_what = what
	_build()
	_began = -1
	_drawn = false
	shown_for = 0.0
	skipped = false
	set_process(true)
	_lay_out()
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	if not Sfx.play("notice"):
		Sfx.play("paper")
	modulate.a = 0.0
	_holder.position = _rest.position + Vector2(0.0, RISE)
	_move = create_tween().set_parallel()
	_move.tween_property(self, "modulate:a", 1.0, IN)
	_move.tween_property(_holder, "position", _rest.position, IN).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if not ArenaPace.wait_for_me and not _choice:
		_leave_alone = create_tween()
		_leave_alone.tween_interval(HOLD)
		_leave_alone.tween_callback(dismiss)
	await dismissed


## Has the notice leave, as the player's press does. Nothing when none is shown.
func dismiss() -> void:
	if not showing or _leaving:
		return
	_leaving = true
	set_process(false)
	if _began >= 0:
		shown_for = (Time.get_ticks_msec() - _began) / 1000.0
	for tween: Tween in [_move, _leave_alone]:
		if tween and tween.is_valid():
			tween.kill()
	_move = create_tween()
	_move.tween_property(self, "modulate:a", 0.0, OUT)
	await _move.finished
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clear()
	showing = false
	dismissed.emit()


## The card nodes on the sheet while a notice is shown: the `cards` first, then the `after`.
## Empty when none is shown.
func shown_cards() -> Array[ArenaCard]:
	return _cards + _after


## The sheet's place on the page while a notice is shown, in the page's coordinates.
func sheet_rect() -> Rect2:
	return get_global_transform() * _rest


## True while a `choice` is shown and not leaving.
func is_choice() -> bool:
	return showing and _choice and not _leaving


## True once a press counts: the notice has been drawn, DEAF seconds have gone, and it is not
## leaving.
func can_press() -> bool:
	return showing and not _leaving and _began >= 0 and Time.get_ticks_msec() - _began >= int(DEAF * 1000.0)


## The place of a choice's card at `point` (in the page's coordinates), or -1. The card lifted
## keeps the pointer over where it lay as well, so that lifting it does not let the pointer go.
func card_at(point: Vector2) -> int:
	if not is_choice():
		return -1
	var order: Array = range(_cards.size())
	if _lifted >= 0:
		order.push_front(_lifted)
	for i: int in order:
		var rect := _cards[i].get_global_rect()
		if i == _lifted:
			rect = rect.merge(rect.grow_side(SIDE_BOTTOM, LIFT))
		if rect.has_point(point):
			return i
	return -1


## Lifts a choice's card at `index` LIFT pixels and brings it to the front; the others lie as
## they were laid. -1 lifts none.
func lift(index: int) -> void:
	_lifted = index if index >= 0 and index < _cards.size() else -1
	for i in mini(_cards.size(), _laid.size()):
		_cards[i].position = _laid[i] - Vector2(0.0, LIFT if i == _lifted else 0.0)
	if _lifted >= 0:
		_sheet.move_child(_cards[_lifted], -1)


## The button's place on the page, in the page's coordinates.
func button_rect() -> Rect2:
	return _button.get_global_rect()


func _input(event: InputEvent) -> void:
	if not showing:
		return
	var key := event as InputEventKey
	var button := event as InputEventMouseButton
	var touch := event as InputEventScreenTouch
	var pressed := false
	if key:
		# A key let go is let through, so that what was held before the notice is not left held.
		if not key.pressed:
			return
		pressed = not key.echo and key.keycode in DISMISS_KEYS
	elif button:
		if not button.pressed:
			return
		pressed = button.button_index == MOUSE_BUTTON_LEFT
	elif touch:
		if not touch.pressed:
			return
		pressed = true
	else:
		return # the pointer may move: the button under it lights
	var skips := false
	if _skip.visible:
		if key:
			skips = not key.echo and key.keycode == KEY_ESCAPE
		else:
			skips = pressed and _skip.get_global_rect().has_point(button.position if button else touch.position)
	if _choice:
		# A choice is answered elsewhere: only a click on its button, once presses count, is
		# let through to the button.
		if button and pressed and can_press() and _button.get_global_rect().has_point(button.position):
			return
		get_viewport().set_input_as_handled()
		return
	get_viewport().set_input_as_handled()
	if (pressed or skips) and can_press():
		skipped = skips
		if skips:
			_skip.held = true
		elif _plate.visible:
			_plate.pin_state(MenuPlate.State.HELD)
		if not Sfx.play("notice_go"):
			Sfx.play("button", 1.0, 0.7)
		dismiss()


# ---------- building ----------

func _build() -> void:
	_clear()
	_tone_name = _what.get("tone", "plain")
	if not TONES.has(_tone_name):
		push_warning("a notice has no tone '%s': it is shown plain." % _tone_name)
		_tone_name = "plain"
	_tone = TONES[_tone_name]
	_choice = bool(_what.get("choice", false))
	_lifted = -1
	_title.text = _what.get("title", "")
	_title.add_theme_color_override("font_color", _tone.title)
	_hint.add_theme_color_override("font_color", _tone.faint)
	_hint.text = _what.get("hint", Text.say("notices.notice.hint"))
	_button.text = _what.get("button", Text.say("notices.notice.continue"))
	_plate.text = _button.text
	_dress_hint()
	var lines: Array = _what.get("lines", [])
	for text: String in lines.slice(0, MOST_LINES):
		var label := Label.new()
		label.text = text
		label.add_theme_font_override("font", _light)
		label.add_theme_font_size_override("font_size", LINE_SIZE)
		label.add_theme_color_override("font_color", _tone.words)
		_dress_label(label)
		_sheet.add_child(label)
		_lines.append(label)
	_cards = _make_cards(_what.get("cards", []))
	_after = _make_cards(_what.get("after", []))
	_dress_button()
	# A new notice's plate answers the pointer again (a press before pinned it held).
	_plate.pin_state(-1)
	_skip.visible = bool(_what.get("skip", false)) and not _choice
	_skip.held = false
	_ring = _what.get("at", Rect2())


func _make_cards(datas: Array) -> Array[ArenaCard]:
	var made: Array[ArenaCard] = []
	for data: Dictionary in datas.slice(0, MOST_CARDS):
		var card := ArenaTravel.make_card(data)
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_sheet.add_child(card)
		made.append(card)
	return made


func _clear() -> void:
	for label in _lines:
		label.queue_free()
	for card: ArenaCard in _cards + _after:
		card.queue_free()
	_lines.clear()
	_cards.clear()
	_after.clear()
	_laid.clear()
	_lifted = -1


func _dress_label(label: Label) -> void:
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _dress_button() -> void:
	# The one button to press: a chalk button filled with the tone's light, or for a plain note
	# the plate, which neither leans nor changes with who has the table.
	var plain: bool = _tone.button.a == 0.0
	_button.visible = not plain
	_plate.visible = plain
	if plain:
		return
	if _choice:
		# No answer of a choice is the one to press first: its button is not filled.
		ArenaControls.dress_dark(_button)
	else:
		ArenaControls.dress_filled(_button, _tone.button)
	_button.lean(_leaning)


# The hint under the button: the sans under a chalk button, MenuStyle's hint style under the plate.
func _dress_hint() -> void:
	if _tone.button.a == 0.0:
		_hint.add_theme_font_override("font", MenuStyle.font(MenuStyle.Style.HINT))
		_hint.add_theme_font_size_override("font_size", MenuStyle.size(MenuStyle.Style.HINT))
		_hint.add_theme_color_override("font_shadow_color", Palette.OUTLINE)
		_hint.add_theme_constant_override("shadow_offset_x", int(MenuStyle.SHADOW.x))
		_hint.add_theme_constant_override("shadow_offset_y", int(MenuStyle.SHADOW.y))
	else:
		_hint.add_theme_font_override("font", _light)
		_hint.add_theme_font_size_override("font_size", HINT_SIZE)
		_hint.remove_theme_color_override("font_shadow_color")
		_hint.remove_theme_constant_override("shadow_offset_x")
		_hint.remove_theme_constant_override("shadow_offset_y")


## The plate a plain note shows in place of the chalk button, for benches and stills.
func plate() -> MenuPlate:
	return _plate


## Hyde has the table (`on`) or Jekyll has it: the button leans forward or stands upright.
func lean(on: bool) -> void:
	_leaning = on
	if showing:
		_dress_button()


# ---------- laying out ----------

# Places everything on the sheet from the top down, then the sheet on the page.
func _lay_out() -> void:
	if not showing:
		return
	var page := size
	var n := _cards.size()
	var m := _after.size()
	var widest := page.x - 2.0 * PAGE_MARGIN - 2.0 * PAD
	var card_scale := CARD_SCALE
	var beside := true
	if m > 0 and _row_width(n, card_scale) + ARROW_ROOM + _row_width(m, card_scale) > widest:
		beside = false
	# The cards' box, at this scale.
	var box := Vector2.ZERO
	if n + m > 0:
		if m == 0:
			box = Vector2(_row_width(n, card_scale), ArenaCard.SIZE.y * card_scale)
		elif beside:
			box = Vector2(_row_width(n, card_scale) + ARROW_ROOM + _row_width(m, card_scale), ArenaCard.SIZE.y * card_scale)
	var inner := clampf(maxf(WIDTH - 2.0 * PAD, box.x), 200.0, widest)
	# The writing's heights at that width.
	var title_height := _height(_title, _heavy, TITLE_SIZE, inner) if _title.text != "" else 0.0
	var line_heights: Array[float] = []
	var written := title_height
	for label in _lines:
		line_heights.append(_height(label, _light, LINE_SIZE, inner))
		written += line_heights[-1] + (LAST_LINE_GAP if label == _lines[-1] else LINE_GAP)
	if not _lines.is_empty():
		written += 6.0
	var plain := _plate.visible
	var hint_height := _height(_hint, _hint.get_theme_font("font"), _hint.get_theme_font_size("font_size"), inner)
	var button_height := MenuPlate.HEIGHT if plain else BUTTON.y
	var foot := button_height + 6.0 + hint_height
	if n + m > 0 and (m > 0 and not beside or box.x > widest):
		# Two rows, one under the other (or one row too wide): as large as the page leaves room for.
		var rows := 2 if m > 0 else 1
		var room := page.y - 2.0 * PAGE_MARGIN - 2.0 * PAD - written - foot - 36.0 - (rows - 1) * ARROW_ROOM_UNDER
		card_scale = minf(card_scale, room / (rows * ArenaCard.SIZE.y))
		while card_scale > LEAST_SCALE and _row_width(maxi(n, m), card_scale) > widest:
			card_scale -= 0.05
		card_scale = maxf(card_scale, LEAST_SCALE)
		box = Vector2(maxf(_row_width(n, card_scale), _row_width(m, card_scale)),
				rows * ArenaCard.SIZE.y * card_scale + (rows - 1) * ARROW_ROOM_UNDER)
		inner = clampf(maxf(inner, box.x), 200.0, widest)
	# From the top down.
	var width := inner + 2.0 * PAD
	var y := PAD
	_title.visible = _title.text != ""
	_title.position = Vector2(PAD, y)
	_title.size = Vector2(inner, title_height)
	y += title_height + (10.0 if title_height > 0.0 else 0.0)
	for i in _lines.size():
		_lines[i].position = Vector2(PAD, y)
		_lines[i].size = Vector2(inner, line_heights[i])
		y += line_heights[i] + (LAST_LINE_GAP if i == _lines.size() - 1 else LINE_GAP)
	_cards_box = Rect2()
	_arrow = PackedVector2Array()
	if n + m > 0:
		y += 14.0
		_cards_box = Rect2(Vector2((width - box.x) * 0.5, y), box)
		var extent := ArenaCard.SIZE * card_scale
		var first_width := _row_width(n, card_scale)
		var second_width := _row_width(m, card_scale)
		if m == 0 or beside:
			_lay_row(_cards, Vector2(_cards_box.position.x, y), card_scale)
			_lay_row(_after, Vector2(_cards_box.position.x + first_width + ARROW_ROOM, y), card_scale)
			if m > 0:
				var middle := Vector2(_cards_box.position.x + first_width + ARROW_ROOM * 0.5, y + extent.y * 0.5)
				_arrow = PackedVector2Array([middle - Vector2(16.0, 0.0), middle + Vector2(16.0, 0.0)])
		else:
			_lay_row(_cards, Vector2((width - first_width) * 0.5, y), card_scale)
			_lay_row(_after, Vector2((width - second_width) * 0.5, y + extent.y + ARROW_ROOM_UNDER), card_scale)
			var middle := Vector2(width * 0.5, y + extent.y + ARROW_ROOM_UNDER * 0.5)
			_arrow = PackedVector2Array([middle - Vector2(0.0, 9.0), middle + Vector2(0.0, 9.0)])
		y += box.y + 8.0
	if plain:
		# 16 px under the lines, past the room the last line already left; under the title or
		# the cards it keeps their own room as well.
		y += PLATE_ROOM - (LAST_LINE_GAP if not _lines.is_empty() else 0.0)
		_plate.position = Vector2((width - PLATE_WIDTH) * 0.5, y)
		_plate.size = Vector2(PLATE_WIDTH, MenuPlate.HEIGHT)
	else:
		y += 14.0
		_button.position = Vector2((width - BUTTON.x) * 0.5, y)
		_button.size = BUTTON
	# The Skip tag: on the button's row, at the sheet's right, clear of the plate's tails.
	_skip.position = Vector2(width - PAD - _skip.size.x, y + (button_height - _skip.size.y) * 0.5)
	y += button_height + 6.0
	_hint.position = Vector2(PAD, y)
	_hint.size = Vector2(inner, hint_height)
	y += hint_height + PAD - 8.0
	_rest = _place(Vector2(width, y))
	_holder.position = _rest.position
	_holder.size = _rest.size
	_sheet.position = Vector2.ZERO
	_sheet.size = _rest.size
	centres.clear()
	for card: ArenaCard in _cards + _after:
		centres.append(get_global_transform() * (_rest.position + card.position + card.pivot_offset))
	lift(_lifted)
	_holder.queue_redraw()
	_sheet.queue_redraw()
	queue_redraw()


func _row_width(count: int, card_scale: float) -> float:
	return count * ArenaCard.SIZE.x * card_scale + maxi(0, count - 1) * CARD_GAP


# Lays a row of cards from its top left corner.
func _lay_row(cards: Array[ArenaCard], from: Vector2, card_scale: float) -> void:
	var extent := ArenaCard.SIZE * card_scale
	for i in cards.size():
		var middle := from + Vector2(i * (extent.x + CARD_GAP) + extent.x * 0.5, extent.y * 0.5)
		cards[i].scale = Vector2(card_scale, card_scale)
		cards[i].position = middle - cards[i].pivot_offset
	if cards == _cards:
		_laid.clear()
		for card in cards:
			_laid.append(card.position)


func _height(label: Label, font: Font, font_size: int, width: float) -> float:
	return ceilf(font.get_multiline_string_size(label.text, HORIZONTAL_ALIGNMENT_CENTER, width, font_size).y)


# Where a sheet of this size lies: at the centre, or moved aside so as not to cover the ringed
# part of the page, on the side with the most room.
func _place(extent: Vector2) -> Rect2:
	var page := Rect2(Vector2.ZERO, size)
	var centred := Rect2((size - extent) * 0.5, extent)
	var ring := _ring_here()
	if not ring.has_area():
		return centred
	var keep_off := ring.grow(RING_GROW + 28.0)
	if not centred.intersects(keep_off):
		return centred
	var inside := page.grow(-PAGE_MARGIN)
	# Each way the sheet can go to clear the ring, and how far it then lies from the centre.
	var ways: Array[Rect2] = [
		Rect2(Vector2(centred.position.x, keep_off.end.y), extent),
		Rect2(Vector2(centred.position.x, keep_off.position.y - extent.y), extent),
		Rect2(Vector2(keep_off.end.x, centred.position.y), extent),
		Rect2(Vector2(keep_off.position.x - extent.x, centred.position.y), extent),
	]
	var best := centred
	var best_shift := INF
	for way in ways:
		if not inside.encloses(way):
			continue
		var shift := way.position.distance_to(centred.position)
		if shift < best_shift:
			best = way
			best_shift = shift
	return best


# The ringed part of the page on this layer, or a rect of no area.
func _ring_here() -> Rect2:
	if not _ring.has_area():
		return Rect2()
	return get_global_transform().affine_inverse() * _ring


# ---------- drawing ----------

# The shade over the table, open over the ringed part; the ring; the line from the sheet to it.
func _draw() -> void:
	_drawn = showing
	var ring := _ring_here()
	if not ring.has_area():
		draw_rect(Rect2(Vector2.ZERO, size), SHADE)
		return
	var open := ring.grow(RING_GROW)
	draw_rect(Rect2(0.0, 0.0, size.x, open.position.y), SHADE)
	draw_rect(Rect2(0.0, open.end.y, size.x, size.y - open.end.y), SHADE)
	draw_rect(Rect2(0.0, open.position.y, open.position.x, open.size.y), SHADE)
	draw_rect(Rect2(open.end.x, open.position.y, size.x - open.end.x, open.size.y), SHADE)
	# The line, from the sheet's edge to the ring's, each at the point nearest the other.
	var from := _nearest(_rest, open.get_center())
	var to := _nearest(open, from)
	from = _nearest(_rest, to)
	if from.distance_to(to) > 4.0:
		draw_line(from, to, Palette.OUTLINE, RING_WIDTH + 3.0, true)
		draw_line(from, to, RING, RING_WIDTH - 1.0, true)
		draw_circle(to, 5.0, Palette.OUTLINE, true, -1.0, true)
		draw_circle(to, 3.5, RING, true, -1.0, true)
	for pass_: Array in [[RING_WIDTH + 4.0, Palette.OUTLINE, 2.0], [RING_WIDTH, RING, 0.0]]:
		var box := StyleBoxFlat.new()
		box.draw_center = false
		box.border_color = pass_[1]
		box.set_border_width_all(int(pass_[0]))
		box.set_corner_radius_all(10)
		box.anti_aliasing = true
		draw_style_box(box, open.grow(pass_[2]))


# The point of `rect` nearest to `point`.
func _nearest(rect: Rect2, point: Vector2) -> Vector2:
	return Vector2(clampf(point.x, rect.position.x, rect.end.x), clampf(point.y, rect.position.y, rect.end.y))


func _draw_shadow() -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(Palette.OUTLINE, 0.0)
	box.shadow_color = Color(Palette.OUTLINE, 0.55)
	box.shadow_size = 14
	box.shadow_offset = Vector2(0.0, 5.0)
	box.set_corner_radius_all(4)
	_holder.draw_style_box(box, Rect2(Vector2.ZERO, _holder.size))


# The sheet: its paper, what its tone lays behind the cards, the arrow, and its edge on top.
func _draw_sheet() -> void:
	draw_sheet(_sheet, Rect2(Vector2.ZERO, _sheet.size), _tone_name, _cards_box,
			hash(_title.text) + _cards.size() * 31 + _after.size() * 7, _arrow)


## Draws a notice's sheet on `on`, over `rect`: its paper in the tone named (a key of TONES),
## what the tone lays behind `box` (the blot of "hyde", the lamp light of "jekyll"; a box of
## no area puts it at the middle of the sheet), an arrow from `arrow[0]` to `arrow[1]` if two
## points are given, and the edge on top. The same `blot_seed` always gives the same blot.
## For another sheet of the same paper; `on` should cut its drawing off at its edge
## (`clip_contents`), since a blot may reach past it.
static func draw_sheet(on: CanvasItem, rect: Rect2, tone_name: String, box: Rect2, blot_seed: int,
		arrow := PackedVector2Array()) -> void:
	var tone: Dictionary = TONES[tone_name]
	var paper := StyleBoxFlat.new()
	paper.bg_color = tone.fill
	paper.set_corner_radius_all(4)
	on.draw_style_box(paper, rect)
	match tone_name:
		"hyde":
			_draw_blot(on, rect, box, blot_seed)
		"jekyll":
			_draw_lamp_light(on, rect, box)
	if arrow.size() == 2:
		var way := (arrow[1] - arrow[0]).normalized()
		var side := Vector2(-way.y, way.x)
		for pass_: Array in [[7.0, Palette.OUTLINE, 3.0], [3.0, tone.arrow, 0.0]]:
			var colour: Color = pass_[1]
			var grow: float = pass_[2]
			on.draw_line(arrow[0] - way * grow * 0.5, arrow[1], colour, pass_[0], true)
			on.draw_colored_polygon(PackedVector2Array([
				arrow[1] + way * (10.0 + grow), arrow[1] + side * (8.0 + grow) - way * grow * 0.4,
				arrow[1] - side * (8.0 + grow) - way * grow * 0.4]), colour)
	var edge := StyleBoxFlat.new()
	edge.draw_center = false
	edge.border_color = tone.edge
	edge.set_border_width_all(2)
	edge.set_corner_radius_all(4)
	on.draw_style_box(edge, rect)
	if tone_name != "plain":
		# A hairline of the owner's light inside the edge.
		var hair := StyleBoxFlat.new()
		hair.draw_center = false
		hair.border_color = Color(tone.title, 0.35)
		hair.set_border_width_all(1)
		hair.set_corner_radius_all(2)
		on.draw_style_box(hair, rect.grow(-5.0))


# Hyde's: a blot of ink behind the cards (or behind the writing, without cards), with drops
# thrown off it, and his light low in it. The same notice always has the same blot.
static func _draw_blot(on: CanvasItem, rect: Rect2, cards_box: Rect2, blot_seed: int) -> void:
	var box := cards_box if cards_box.has_area() else Rect2(rect.size.x * 0.25, rect.size.y * 0.3, rect.size.x * 0.5, rect.size.y * 0.3)
	var rng := RandomNumberGenerator.new()
	rng.seed = blot_seed
	var middle := box.get_center()
	var reach := Vector2(box.size.x * 0.5 + 34.0, box.size.y * 0.5 + 6.0)
	# The body, then a deeper bloom inside it: each an oval with an uneven edge of small lobes.
	for layer: Array in [[Palette.INK_BODY, 1.0, 30], [Palette.INK_BLOOM, 0.7, 20]]:
		var colour: Color = layer[0]
		var share: float = layer[1]
		var oval := reach * share
		on.draw_set_transform(middle, 0.0, Vector2(oval.x / oval.y, 1.0))
		on.draw_circle(Vector2.ZERO, oval.y, colour, true, -1.0, true)
		on.draw_set_transform(Vector2.ZERO)
		for i: int in layer[2]:
			var angle := (i + rng.randf_range(-0.4, 0.4)) * TAU / float(layer[2])
			var radius := rng.randf_range(9.0, 24.0) * share
			var at := middle + Vector2(cos(angle) * oval.x, sin(angle) * oval.y) * rng.randf_range(0.9, 1.0)
			on.draw_circle(at, radius, colour, true, -1.0, true)
	# His light, low in the blot.
	for i in 6:
		on.draw_set_transform(middle + Vector2(0.0, reach.y * 0.25), 0.0, Vector2(reach.x / reach.y, 1.0))
		on.draw_circle(Vector2.ZERO, reach.y * (0.95 - i * 0.13), Color(Palette.HYDE, 0.035), true, -1.0, true)
	on.draw_set_transform(Vector2.ZERO)
	# Drops thrown off it.
	for i in 14:
		var angle := rng.randf() * TAU
		var far := rng.randf_range(1.02, 1.3)
		var at := middle + Vector2(cos(angle) * reach.x * far, sin(angle) * reach.y * far)
		on.draw_circle(at, rng.randf_range(2.0, 6.5), Palette.INK_BODY if i % 3 else Palette.INK_BLOOM, true, -1.0, true)


# Jekyll's: a lamp's light falling from over the cards onto clean paper.
static func _draw_lamp_light(on: CanvasItem, rect: Rect2, cards_box: Rect2) -> void:
	var box := cards_box if cards_box.has_area() else Rect2(rect.size.x * 0.25, rect.size.y * 0.3, rect.size.x * 0.5, rect.size.y * 0.3)
	var middle := Vector2(rect.size.x * 0.5, box.position.y + box.size.y * 0.4)
	var reach := Vector2(maxf(box.size.x * 0.5 + 90.0, rect.size.x * 0.42), box.size.y * 0.5 + 60.0)
	on.draw_set_transform(middle, 0.0, Vector2(reach.x / reach.y, 1.0))
	for i in 40:
		on.draw_circle(Vector2.ZERO, reach.y * (1.0 - i / 40.0), Color(Palette.JEKYLL, 0.007), true, -1.0, true)
	on.draw_set_transform(Vector2.ZERO)
