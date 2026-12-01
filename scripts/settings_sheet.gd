class_name SettingsSheet
extends CanvasLayer
## The settings sheet: the player's settings (Settings) on a panel like the places' (PlacePanel),
## laid over whatever screen opened it, above everything on that screen: a scrim over the
## screen, then the deeper veil. Drawn with MenuStyle, alike whoever has the table.
##
##   var sheet := SettingsSheet.open(self)
##   sheet.closed.connect(_on_settings_closed)
##
## Rows: Music and Effects (sliders, 0 to 100 by 10), Full screen, Reduce flashes, Story, Hover
## notes and Send play data (switches), Quit game, Close. Up and Down choose a row, Left and Right move a
## slider or flip a switch, Enter (or Space) flips a switch, quits on Quit game or closes on
## Close, Escape closes. On the Web there is no Quit game row (a page is not quit), and Close
## is the eighth. The mouse works on every row: a click flips a switch, a click or a drag on a
## slider sets it. A switch flips as it is pressed (on the Web, full screen is let in only
## from the press itself); Quit game and Close are taken when the key or the button is let
## go over them, as every row and plate is. A click outside the panel closes the sheet.
##
## A setting's row has its name at the left (sentence case) and its control at the right: a
## switch is a diamond and On, or a bare stroke and Off; a slider is a rule with a diamond
## for its thumb and its number. Quit game is a row in capitals, in the middle; Close is the
## sheet's plate. The sheet takes the pointer in
## its own `_input`, before any screen's, so no click goes through it. Every change is applied
## and kept at once (Settings.set_*). Letting go of the Effects slider, or a step of it by key,
## plays one short sound at the new level.
##
## While it is open the screen under it takes no key and no click: a key pressed goes to the
## sheet alone (a key let go is let through, so nothing under it is left held). A screen that
## takes Escape itself asks `SettingsSheet.is_open()` first.

## The sheet has been closed (it is freed after).
signal closed
## Quit game was chosen: the game quits once its sound has been heard.
signal quitting

## The rows, in their places on a desktop: on the Web, QUIT is left out and CLOSE is eighth.
enum Row { MUSIC, EFFECTS, FULL_SCREEN, REDUCE_FLASHES, STORY, HOVER_NOTES, SEND_PLAY,
		QUIT, CLOSE }

## Above every layer a screen has of its own.
const LAYER := 100
const HEADING := "screens.settings.heading"
const ROWS: Array[String] = ["screens.settings.music", "screens.settings.effects",
		"screens.settings.full_screen", "screens.settings.reduce_flashes", "screens.settings.story",
		"screens.settings.hover_notes", "screens.settings.send_play", "screens.settings.quit",
		"screens.settings.close"]
const NOTE := "screens.settings.note"
## The panel's width; it widens itself if its writing needs more.
const WIDTH := 540.0
## How long the button sound is let play before the game quits, in seconds.
const QUIT_DELAY := 0.15
## A slider's step, and its ends.
const STEP := 10
const MOST := 100
## The sound a change of the Effects level is heard by: short and quiet.
const EFFECTS_SOUND := "button"

## How many sheets are open now.
static var _open_count := 0

## The settings shown and changed: the Settings autoload, or another (a test's).
var settings: Node
var _shade := ColorRect.new()
var _panel := _Panel.new()
var _is_open := false
## The rows shown, in their places (each a Row).
var _rows: Array[int] = []


## Opens a sheet over `parent`'s screen (added under `parent`, drawn above all of it) and
## returns it. `accent` (that screen's light) gives the tick of the selection moving; the
## sheet looks the same whoever has the table.
static func open(parent: Node, accent: Color = Palette.JEKYLL) -> SettingsSheet:
	var sheet := SettingsSheet.new()
	if parent.is_inside_tree():
		sheet.settings = parent.get_node_or_null("/root/Settings")
	sheet._panel.accent = accent
	parent.add_child(sheet)
	return sheet


## True where the game can quit itself: not on the Web.
static func can_quit() -> bool:
	return not OS.has_feature("web")


## For a still taken on a desktop: the rows as on the Web, without Quit game.
func show_web_rows() -> void:
	_set_rows(false)


## True while any settings sheet is open.
static func is_open() -> bool:
	return _open_count > 0


func _init() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	_shade.color = MenuStyle.SCRIM
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_shade.gui_input.connect(_on_shade_input)
	add_child(_shade)
	_panel.sheet = self
	_panel.deep = true
	_panel._note_centred = true
	_panel.row_chosen.connect(_on_row_chosen)
	add_child(_panel)
	_panel.set_heading(Text.say(HEADING))
	_panel.note = Text.say(NOTE)
	_panel.size.x = WIDTH
	_set_rows(can_quit())
	_is_open = true
	_open_count += 1


func _ready() -> void:
	_read_window()
	_panel.resized.connect(_place)
	get_viewport().size_changed.connect(_place)
	_place()
	_play("paper", 1.0, 0.8)


func _exit_tree() -> void:
	_forget()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_forget()


# Shows the rows, with Quit game when `quit`, and selects the first.
func _set_rows(quit: bool) -> void:
	_rows.clear()
	var rows: Array = []
	for row in Row.values():
		if row == Row.QUIT and not quit:
			continue
		_rows.append(row)
		rows.append({text = Text.say(ROWS[row]), forward = row == Row.CLOSE})
	_panel.set_rows(rows, false)


# No longer counted as open.
func _forget() -> void:
	if _is_open:
		_is_open = false
		_open_count -= 1


## Closes the sheet: `closed` is sent and the sheet is freed.
func close() -> void:
	if not _is_open:
		return
	_forget()
	_play("paper", 0.85, 0.45)
	closed.emit()
	queue_free()


## The selected row (a Row).
func selected() -> int:
	return row_at(_panel.selected())


## Selects a row (a Row; on the Web, QUIT selects nothing).
func select(row: int) -> void:
	var place := _rows.find(row)
	if place >= 0:
		_panel.select(place)


## The row (a Row) in a place on the panel, or -1.
func row_at(place: int) -> int:
	return _rows[place] if place >= 0 and place < _rows.size() else -1


## A key pressed, as the sheet takes it. True if it was one of the sheet's keys.
func press(keycode: Key, echo: bool = false) -> bool:
	match keycode:
		KEY_UP:
			_panel.move_selection(-1)
		KEY_DOWN:
			_panel.move_selection(1)
		KEY_LEFT:
			_change(selected(), -1)
		KEY_RIGHT:
			_change(selected(), 1)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			if not echo:
				if is_switch(selected()):
					_take(selected())
				else:
					# Quit game or Close: held down now, taken when the key is let go.
					_panel.hold_key()
		KEY_ESCAPE:
			if not echo:
				close()
		_:
			return false
	return true


## A key let go, as the sheet takes it: Enter or Space let go takes Quit game or Close, if it
## went down on them. True if it did.
func release(keycode: Key) -> bool:
	if keycode not in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE] or not _panel.let_go_key():
		return false
	_take(selected())
	return true


func _input(event: InputEvent) -> void:
	if not _is_open:
		return
	if event is InputEventMouse or event is InputEventScreenTouch or event is InputEventScreenDrag:
		# The pointer is the sheet's too: a screen's own `_input` (which comes before the GUI)
		# must not take a click meant for the sheet. Touch reaches it as the mouse.
		if is_inside_tree():
			get_viewport().set_input_as_handled()
		if event is InputEventMouse:
			point(event)
		return
	var key := event as InputEventKey
	if not key:
		return
	if not key.pressed:
		# Let through (nothing under the sheet is left held), but for the one that takes a row.
		if release(key.keycode) and is_inside_tree():
			get_viewport().set_input_as_handled()
		return
	# Every key pressed is the sheet's while it is open.
	if is_inside_tree():
		get_viewport().set_input_as_handled()
	press(key.keycode, key.echo)


## A mouse event, in the window's coordinates, as the sheet takes it: on the panel (or while a
## slider is dragged) it goes to the panel; a left press outside the panel closes the sheet.
func point(event: InputEventMouse) -> void:
	var local := _panel.get_global_transform_with_canvas().affine_inverse() * event.position
	var button := event as InputEventMouseButton
	if _panel._dragging < 0 and not Rect2(Vector2.ZERO, _panel.size).has_point(local):
		if button and button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
			close()
		return
	var moved := event.duplicate() as InputEventMouse
	moved.position = local
	_panel._gui_input(moved)


# A click let go over Quit game or Close (the panel's own way of taking a row).
func _on_row_chosen(place: int) -> void:
	var row := row_at(place)
	if row == Row.QUIT or row == Row.CLOSE:
		_take(row)


func _on_shade_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button and button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
		close()
	_shade.accept_event()


## The window's real mode: on the Web, the browser's Escape leaves full screen unasked.
func _read_window() -> void:
	if settings == null:
		return
	var mode := DisplayServer.window_get_mode()
	settings.full_screen = mode == DisplayServer.WINDOW_MODE_FULLSCREEN \
			or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN


func _place() -> void:
	var view := get_viewport().get_visible_rect().size
	_panel.position = ((view - _panel.size) * 0.5).floor()


## The row's level, 0 to 100 (a slider), 1 or 0 (a switch), or -1.
func level(row: int) -> int:
	if settings == null:
		return -1
	match row:
		Row.MUSIC:
			return settings.music
		Row.EFFECTS:
			return settings.effects
		Row.FULL_SCREEN:
			return 1 if settings.full_screen else 0
		Row.REDUCE_FLASHES:
			return 1 if settings.reduce_flashes else 0
		Row.STORY:
			return 1 if settings.story else 0
		Row.HOVER_NOTES:
			return 1 if settings.hover_notes else 0
		Row.SEND_PLAY:
			return 1 if settings.send_play else 0
	return -1


static func is_slider(row: int) -> bool:
	return row == Row.MUSIC or row == Row.EFFECTS


static func is_switch(row: int) -> bool:
	return row in [Row.FULL_SCREEN, Row.REDUCE_FLASHES, Row.STORY, Row.HOVER_NOTES, Row.SEND_PLAY]


## Left or Right on a row: a slider by a step, a switch flipped.
func _change(row: int, direction: int) -> void:
	if is_slider(row):
		if set_level(row, level(row) + direction * STEP):
			_heard(row)
		else:
			_play("refuse")
	elif is_switch(row):
		_flip(row)


## Enter or a click on a row.
func _take(row: int) -> void:
	if is_switch(row):
		_flip(row)
	elif row == Row.QUIT:
		_quit()
	elif row == Row.CLOSE:
		_play("button")
		close()


# A run kept is saved at every rest (RunSave), so nothing more is kept before quitting.
func _quit() -> void:
	if not can_quit():
		return
	_play("button")
	quitting.emit()
	if not is_inside_tree():
		return
	# The tree's own timer, so that closing the sheet meanwhile does not call the quit off.
	var tree := get_tree()
	tree.create_timer(QUIT_DELAY, true, false, true).timeout.connect(tree.quit)


## Sets a slider to `value` (to the nearest step, within 0 and 100). True if it changed.
func set_level(row: int, value: int) -> bool:
	if settings == null:
		return false
	var to := clampi(roundi(value / float(STEP)) * STEP, 0, MOST)
	if to == level(row):
		return false
	if row == Row.MUSIC:
		settings.set_music(to)
	elif row == Row.EFFECTS:
		settings.set_effects(to)
	_panel.queue_redraw_rows()
	return true


## The sound a slider's new level is heard by: Effects plays a short sound at that level;
## Music is heard as it plays, so it only ticks.
func _heard(row: int) -> void:
	if row == Row.EFFECTS:
		_play(EFFECTS_SOUND)
	elif is_inside_tree():
		_panel.tick()


# A sound, when the sheet is on a screen (not in a test).
func _play(sound: String, pitch: float = 1.0, volume: float = 1.0) -> void:
	if is_inside_tree():
		Sfx.play(sound, pitch, volume)


# Called from the click or the key itself: on the Web, full screen is let in only from there.
func _flip(row: int) -> void:
	if settings == null:
		return
	if row == Row.FULL_SCREEN:
		settings.set_full_screen(not settings.full_screen)
	elif row == Row.REDUCE_FLASHES:
		settings.set_reduce_flashes(not settings.reduce_flashes)
	elif row == Row.STORY:
		settings.set_story(not settings.story)
	elif row == Row.HOVER_NOTES:
		settings.set_hover_notes(not settings.hover_notes)
	elif row == Row.SEND_PLAY:
		settings.set_send_play(not settings.send_play)
	_play("button")
	_panel.queue_redraw_rows()


## The place panel, with each setting's control drawn at the right of its row.
class _Panel extends PlacePanel:
	const SLIDER := 190.0 # a slider's rule
	const THUMB := 10.0 # its diamond
	const CONTROL_GAP := 12.0 # between a slider's rule and its number, a switch's mark and its word
	const NAME := MenuStyle.Style.NAME
	const VALUE := MenuStyle.Style.VALUE
	const NUMBER := MenuStyle.Style.NUMBER

	var sheet: SettingsSheet
	## The slider being dragged, -1 if none.
	var _dragging := -1

	func tick() -> void:
		_tick()

	func _notification(what: int) -> void:
		# A panel freed without ever being on a screen (a test's) has not taken its list in.
		if what == NOTIFICATION_PREDELETE and is_instance_valid(_list) and not _list.get_parent():
			_list.free()

	func queue_redraw_rows() -> void:
		_redraw()

	## Enter or Space pressed on the selected row: it is held down until let go.
	func hold_key() -> void:
		_key_held = true
		_redraw()

	## Enter or Space let go: true if it was held down on the selected row.
	func let_go_key() -> bool:
		var was := _key_held
		_key_held = false
		_redraw()
		return was

	func _gui_input(event: InputEvent) -> void:
		var button := event as InputEventMouseButton
		var motion := event as InputEventMouseMotion
		if _dragging >= 0:
			if motion:
				sheet.set_level(_dragging, _level_at(motion.position.x))
			elif button and button.button_index == MOUSE_BUTTON_LEFT and not button.pressed:
				if _dragging == SettingsSheet.Row.EFFECTS:
					sheet._heard(_dragging)
				_dragging = -1
			accept_event()
			return
		if button and button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
			var place := _row_at(button.position)
			var row := sheet.row_at(place)
			if SettingsSheet.is_slider(row):
				select(place)
				_dragging = row
				if sheet.set_level(row, _level_at(button.position.x)) and row == SettingsSheet.Row.MUSIC:
					tick()
				accept_event()
				return
			if SettingsSheet.is_switch(row):
				# Flipped as it is pressed: on the Web, full screen is let in only from the press.
				select(place)
				sheet._take(row)
				accept_event()
				return
		# Quit game and Close: held while the button is down, taken when let go over them.
		super._gui_input(event)
		accept_event()

	## The right end of the controls.
	func _right() -> float:
		return size.x - PAD

	## The room a slider's number takes at its right.
	func _number_room() -> float:
		return MenuStyle.width(NUMBER, str(SettingsSheet.MOST))

	## The slider's rule, in the panel's coordinates: x from and to.
	func _track() -> Vector2:
		var to := _right() - _number_room() - CONTROL_GAP
		return Vector2(to - SLIDER, to)

	func _level_at(x: float) -> int:
		var track := _track()
		return roundi(clampf((x - track.x) / (track.y - track.x), 0.0, 1.0) * SettingsSheet.MOST)

	func _draw_row(index: int, rect: Rect2) -> void:
		var row := sheet.row_at(index) if sheet else -1
		var level := sheet.level(row) if sheet else -1
		if not (SettingsSheet.is_slider(row) or SettingsSheet.is_switch(row)):
			# Quit game does something: a row as the menus' are, in capitals, in the middle.
			var was := _words_left
			_words_left = false
			super._draw_row(index, rect)
			_words_left = was
			return
		var chosen := index == selected()
		var mid := rect.get_center().y
		var marks := DIAMOND_GAP + MenuStyle.DIAMOND_SIZE * 0.5
		var left := PAD + marks + DIAMOND_SLIDE * 0.5
		if chosen:
			# One diamond, at the left, slid in from a little further out.
			var out := DIAMOND_SLIDE * (1.0 - _slide)
			MenuStyle.draw_diamond(_list, Vector2(left - marks - out, mid), Color(Palette.JEKYLL, _slide))
		MenuStyle.draw_label(_list, Vector2(left, mid), _rows[index].text, NAME,
				Palette.HOT if chosen else Palette.CHALK_2, HORIZONTAL_ALIGNMENT_LEFT)
		if level < 0:
			return
		if SettingsSheet.is_slider(row):
			var track := _track()
			var at := roundf(lerpf(track.x, track.y, level / float(SettingsSheet.MOST)))
			MenuStyle.draw_quiet_rule(_list, Vector2(at, mid), Vector2(track.y, mid))
			if at > track.x:
				_list.draw_line(Vector2(track.x, mid), Vector2(at, mid),
						Palette.JEKYLL if chosen else Palette.CHALK_2, MenuStyle.RULE_WIDTH, true)
			MenuStyle.draw_solid_diamond(_list, Vector2(at, mid), Palette.HOT if chosen else Palette.CHALK, THUMB)
			MenuStyle.draw_label(_list, Vector2(_right(), mid), str(level), NUMBER, Palette.CHALK,
					HORIZONTAL_ALIGNMENT_RIGHT)
			return
		# A switch: its word in a column of its own at the right, its mark before it.
		var on_word := Text.say("screens.settings.on")
		var off_word := Text.say("screens.settings.off")
		var word_x := _right() - maxf(MenuStyle.width(VALUE, on_word), MenuStyle.width(VALUE, off_word))
		var mark := Vector2(word_x - CONTROL_GAP - MenuStyle.DIAMOND_SIZE * 0.5, mid)
		if level > 0:
			MenuStyle.draw_diamond(_list, mark, Palette.JEKYLL)
			MenuStyle.draw_label(_list, Vector2(word_x, mid), on_word, VALUE, Palette.CHALK,
					HORIZONTAL_ALIGNMENT_LEFT)
		else:
			MenuStyle.draw_bare_diamond(_list, mark)
			MenuStyle.draw_label(_list, Vector2(word_x, mid), off_word, VALUE, Palette.CHALK_2,
					HORIZONTAL_ALIGNMENT_LEFT)
