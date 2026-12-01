class_name MenuPlate
extends Control
## The plate: the one way forward on a screen (Begin, Leave, Close the journal, Close). A
## label between two rules, a diamond each side of it, a tail each side at mid-height and a
## band behind, all drawn with MenuStyle. One on a screen.
##
##   var plate := MenuPlate.new()
##   plate.text = "Leave"
##   plate.pressed.connect(_leave)
##   add_child(plate)
##   plate.position = Vector2(461, 520) # its rect is the plate from rule to rule
##
## Its rect is the plate itself: 48 px from rule to rule, at least 230 px wide (it grows with
## its label). The band and the tails reach past it by `OVERHANG` on every side; leave that
## room clear. A click (released over it) or Enter/Space while it has focus presses it.
## Hover and focus look alike (chosen). With Reduce flashes on, states change at once.
##
## A `note` is read, not pressed: it is written after the label, past a point, in the value
## style (sentence case), between the same two diamonds. Leave uses it for the night to come.

## Pressed by a click released over it, or by Enter or Space while it has focus.
signal pressed

## The four looks of a plate.
enum State { REST, CHOSEN, HELD, OFF }

const HEIGHT := 48.0 # from rule to rule
const MIN_WIDTH := 230.0
const END_ROOM := 20.0 # between a diamond and the plate's end, at the least
const DIAMOND_GAP := 12.0 # between the label and a diamond
const TAIL_GAP := 6.0 # between a diamond and its tail
const BAND_PAST := 52.0 # the band fades out over this far beyond each end
const BAND_OVER := 8.0 # and over this far above and below the rules
## How far the band and tails reach outside the plate's rect, each side (x) and above and below (y).
const OVERHANG := Vector2(BAND_PAST, BAND_OVER)
const TAIL_REST := 26.0 # how far the tails reach past the plate's ends, at rest
const TAIL_CHOSEN := 52.0
const TAIL_HELD := 8.0
## Between the label and its note: a point, with this much room each side of it.
const NOTE_GAP := 10.0

## The words on the plate, as given: it sets them in capitals.
@export var text := "":
	set(value):
		text = value
		update_minimum_size()
		queue_redraw()

## Words read after the label, in the value style, or "" for none.
@export var note := "":
	set(value):
		note = value
		update_minimum_size()
		queue_redraw()

## A plate that cannot be pressed: quiet rules, no tails, and it takes no focus.
@export var disabled := false:
	set(value):
		disabled = value
		focus_mode = Control.FOCUS_NONE if disabled else Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_ARROW if disabled else Control.CURSOR_POINTING_HAND
		if disabled:
			_mouse_down = false
			_key_down = false
			if is_inside_tree() and has_focus():
				release_focus()
		_update_state()

var _hovered := false
var _focused := false
var _mouse_down := false # pressed on the plate; held while the pointer stays over it
var _key_down := false
var _pinned := -1 # a State shown whatever the pointer and keys do (benches), or -1

# Moving parts, 0 to 1: how chosen (diamonds, tails, band) and how held (tails, band).
var _chosen := 0.0
var _held := 0.0
var _tween: Tween


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	size = Vector2(MIN_WIDTH, HEIGHT)


## The look the plate has now.
func state() -> State:
	if _pinned >= 0:
		return _pinned as State
	if disabled:
		return State.OFF
	if (_mouse_down and _hovered) or _key_down:
		return State.HELD
	if _hovered or _focused:
		return State.CHOSEN
	return State.REST


## Shows one state whatever the pointer and keys do, at once; `-1` lets them choose again.
## For benches and stills, and for a list that draws a plate among its rows and tells it its
## look (PlacePanel), which passes `now` false to have it move as it would by itself.
func pin_state(shown: int, now := true) -> void:
	_pinned = shown
	_update_state(now)


## Presses the plate as a click would, unless it cannot be pressed.
func press() -> void:
	if not disabled:
		pressed.emit()


## How far each tail reaches past the plate's end now (for tests and benches).
func tail_reach() -> float:
	if state() == State.OFF:
		return 0.0
	return lerpf(lerpf(TAIL_REST, TAIL_CHOSEN, _chosen), TAIL_HELD, _held)


func _get_minimum_size() -> Vector2:
	var side := DIAMOND_GAP + MenuStyle.DIAMOND_SIZE + END_ROOM
	return Vector2(maxf(MIN_WIDTH, _line_width() + side * 2.0), HEIGHT)


# How wide the label and its note are written, with the point between them.
func _line_width() -> float:
	var w := MenuStyle.width(MenuStyle.Style.PLATE, text)
	if not note.is_empty():
		w += NOTE_GAP * 2.0 + MenuStyle.width(MenuStyle.Style.VALUE, note)
	return w


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_MOUSE_ENTER:
			_hovered = true
			_update_state()
		NOTIFICATION_MOUSE_EXIT:
			_hovered = false
			_update_state()
		NOTIFICATION_FOCUS_ENTER:
			_focused = true
			_update_state()
		NOTIFICATION_FOCUS_EXIT:
			_focused = false
			_key_down = false
			_update_state()
		NOTIFICATION_VISIBILITY_CHANGED:
			if not is_visible_in_tree():
				_mouse_down = false
				_key_down = false
				_update_state(true)


func _gui_input(event: InputEvent) -> void:
	if disabled:
		return
	var motion := event as InputEventMouseMotion
	if motion and _mouse_down:
		# The pointer is held by the plate while the button is down: follow it in and out.
		var over := Rect2(Vector2.ZERO, size).has_point(motion.position)
		if over != _hovered:
			_hovered = over
			_update_state()
		return
	var button := event as InputEventMouseButton
	if button and button.button_index == MOUSE_BUTTON_LEFT:
		if button.pressed:
			_hovered = true
			_mouse_down = true
			_update_state()
		elif _mouse_down:
			_mouse_down = false
			_hovered = Rect2(Vector2.ZERO, size).has_point(button.position)
			_update_state()
			if _hovered:
				pressed.emit()
		accept_event()
		return
	if event is InputEventKey and event.is_action("ui_accept") and not event.is_echo():
		if event.is_pressed():
			_key_down = true
			_update_state()
		elif _key_down:
			_key_down = false
			_update_state()
			pressed.emit()
		accept_event()


# Moves the diamonds, tails and band to the state's place over MenuStyle's time (at once with
# Reduce flashes on, out of a tree, or when `now`). The label changes at once.
func _update_state(now := false) -> void:
	var s := state()
	var chosen := 1.0 if s == State.CHOSEN or s == State.HELD else 0.0
	var held := 1.0 if s == State.HELD else 0.0
	if _tween:
		_tween.kill()
		_tween = null
	var time := MenuStyle.motion_time()
	if now or time <= 0.0 or not is_inside_tree():
		_chosen = chosen
		_held = held
	else:
		_tween = create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		_tween.tween_property(self, "_chosen", chosen, time)
		_tween.tween_property(self, "_held", held, time)
		_tween.tween_method(func(_t: float) -> void: queue_redraw(), 0.0, 1.0, time)
	queue_redraw()


func _draw() -> void:
	var s := state()
	var off := s == State.OFF
	var box := Rect2(Vector2.ZERO, size)
	var mid := box.get_center()

	# The band: veil, deeper when chosen, INK_BODY while held.
	var band := MenuStyle.VEIL
	if not off:
		band = MenuStyle.VEIL.lerp(MenuStyle.VEIL_DEEP, _chosen).lerp(Palette.INK_BODY, _held)
	MenuStyle.draw_band(self, box.grow_individual(BAND_PAST, BAND_OVER, BAND_PAST, BAND_OVER), band,
			BAND_PAST, BAND_OVER)

	# One rule along the top and one along the bottom; quiet when it cannot be pressed.
	var top_l := Vector2(0.0, 0.0)
	var top_r := Vector2(size.x, 0.0)
	var bottom_l := Vector2(0.0, size.y)
	var bottom_r := Vector2(size.x, size.y)
	if off:
		MenuStyle.draw_quiet_rule(self, top_l, top_r)
		MenuStyle.draw_quiet_rule(self, bottom_l, bottom_r)
	else:
		MenuStyle.draw_rule(self, top_l, top_r)
		MenuStyle.draw_rule(self, bottom_l, bottom_r)

	# The diamonds, 12 px from the label.
	var half := _line_width() * 0.5
	var d := half + DIAMOND_GAP + MenuStyle.DIAMOND_SIZE * 0.5
	var left_colour := Palette.RULE if off else Palette.CHALK_3.lerp(Palette.JEKYLL, _chosen)
	var right_colour := Palette.RULE if off else Palette.CHALK_3.lerp(Palette.HYDE, _chosen)
	MenuStyle.draw_diamond(self, mid - Vector2(d, 0.0), left_colour)
	MenuStyle.draw_diamond(self, mid + Vector2(d, 0.0), right_colour)

	# The tails: from 6 px outside each diamond out past the plate's end.
	if not off:
		var tail := d + MenuStyle.DIAMOND_SIZE * 0.5 + TAIL_GAP
		var reach := tail_reach()
		draw_line(mid - Vector2(tail, 0.0), Vector2(-reach, mid.y), Palette.JEKYLL, MenuStyle.RULE_WIDTH, true)
		draw_line(mid + Vector2(tail, 0.0), Vector2(size.x + reach, mid.y), Palette.HYDE, MenuStyle.RULE_WIDTH, true)

	# The label: CHALK at rest, HOT with a faint JEKYLL glow when chosen, 1 px lower held.
	# Its note follows it: CHALK_2 at rest, CHALK when chosen, CHALK_3 when it cannot be pressed.
	var at := mid + (Vector2(0.0, 1.0) if s == State.HELD else Vector2.ZERO)
	at.x -= half
	var left := HORIZONTAL_ALIGNMENT_LEFT
	var note_colour := Palette.CHALK
	match s:
		State.OFF:
			MenuStyle.draw_label(self, at, text, MenuStyle.Style.PLATE, Palette.CHALK_3, left)
			note_colour = Palette.CHALK_3
		State.REST:
			MenuStyle.draw_label(self, at, text, MenuStyle.Style.PLATE, Palette.CHALK, left)
			note_colour = Palette.CHALK_2
		_:
			var glow := Color(Palette.JEKYLL, 0.22)
			for o: Vector2 in [Vector2(-1.5, 0.0), Vector2(1.5, 0.0), Vector2(0.0, -1.5), Vector2(0.0, 1.0)]:
				MenuStyle.draw_label(self, at + o, text, MenuStyle.Style.PLATE, glow, left)
			MenuStyle.draw_label(self, at, text, MenuStyle.Style.PLATE, Palette.HOT, left)
	if not note.is_empty():
		var x := at.x + MenuStyle.width(MenuStyle.Style.PLATE, text) + NOTE_GAP
		draw_circle(Vector2(x, at.y), 1.5, note_colour, true, -1.0, true)
		MenuStyle.draw_label(self, Vector2(x + NOTE_GAP, at.y), note, MenuStyle.Style.VALUE, note_colour, left)
