class_name CornerTags
extends Control
## Help and Settings: a pair of tags in a screen's top-right corner, drawn with MenuStyle.
## Help opens the help book (HelpBook), Settings the settings sheet (SettingsSheet); F1 and F2
## do the same from anywhere on the screen. The pair looks the same on every screen, whoever
## has the table, except on the arena's page, where `chalk` draws the two as its chalk buttons
## (ChalkButton), which `lean` while Hyde has the table. Either look takes keys and clicks the
## same way.
##
##   CornerTags.add_to(self, Palette.JEKYLL)
##
## A screen with its own help book gives `help`, a Callable that opens it and returns true if
## it did; otherwise the pair lays a book of its own on the screen, under the pair, and opens
## that. The tags take no focus, so the screen's keys never land on them. Escape and the keys
## of an open book or sheet are theirs. While a book is open, either book, Help (or F1) closes
## it, and Settings (or F2) closes it and opens the sheet. `--settings` opens the sheet for a
## still (`--web` with it shows the Web's rows), `--book` the help book, and `--tag=help` (or
## `settings`) draws that tag as under the pointer.

## The sheet has been opened from its tag or by F2.
signal opened(sheet: SettingsSheet)

## A tag's drawn height, and the height a click finds it in.
const HEIGHT := 36.0
const HIT := 44.0
## From a tag's ends to its word.
const INSIDE := 12.0
## Between the two tags, and from the pair to the screen's top and right edges.
const GAP := 10.0
const EDGE := 12.0
## How far a tag held down is drawn lower.
const LOWER := 1.0
## From the middle of the word to the quiet rule under it.
const RULE_DROP := 9.0
## A chalk button's box, as the arena's Hint, and its word's size.
const CHALK_BOX := Vector2(64.0, 24.0)
const CHALK_WORD := 14
const HELP_KEY := KEY_F1
const SETTINGS_KEY := KEY_F2
const HELP_WORDS := "screens.corner.help"
const SETTINGS_WORDS := "screens.corner.settings"

## The light of the sheet's chosen row, or a Callable that gives it when the sheet opens.
var accent: Variant = Palette.JEKYLL
## Opens the screen's own help book; returns true if it opened. Empty: the pair's own book.
var help: Callable
## The pair's own book's colours, and the numbers it tells.
var book_hyde := false
var book_dials: RulesDials

var _book: HelpBook
var _tags: Array[Tag] = []


## Makes a pair, lays it in `screen`'s top-right corner and adds it, last, to `screen`.
## `hyde` and `dials` are for the pair's own help book; `open_help` is the screen's own.
static func add_to(screen: Control, sheet_accent: Variant = Palette.JEKYLL, hyde := false,
		dials: RulesDials = null, open_help := Callable()) -> CornerTags:
	var pair := CornerTags.new()
	pair.accent = sheet_accent
	pair.book_hyde = hyde
	pair.book_dials = dials
	pair.help = open_help
	if not open_help.is_valid():
		pair._book = HelpBook.new()
		screen.add_child(pair._book)
	screen.add_child(pair)
	return pair


## A tag: its word in capitals on a patch of veil, a quiet rule under the word; or, once
## `chalk` is called, a chalk button of the arena's page that shows the tag's state.
class Tag:
	extends Control

	var words := ""
	var lit := false:
		set(value):
			if value != lit:
				lit = value
				_show()
	var held := false:
		set(value):
			if value != held:
				held = value
				_show()

	# The chalk button drawn for the tag, its boxes at rest, lit and held, and its word's colours.
	var _chalk: ChalkButton
	var _boxes := {}
	var _word := Color.WHITE
	var _word_lit := Color.WHITE

	func _init(key: String) -> void:
		words = Text.say(key)
		focus_mode = Control.FOCUS_NONE
		mouse_filter = Control.MOUSE_FILTER_PASS
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		size = Vector2(MenuStyle.width(MenuStyle.Style.TAG, words) + 2.0 * INSIDE, HIT)
		mouse_entered.connect(func() -> void: lit = true)
		mouse_exited.connect(func() -> void:
			lit = false
			held = false)

	## Draws the tag from now on as a chalk button, sized as the arena's Hint, or wider for its
	## word. The button takes no pointer: the tag's `lit` and `held` choose its box.
	func chalk() -> void:
		_chalk = ChalkButton.new()
		_chalk.text = words
		_chalk.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_chalk.add_theme_font_size_override("font_size", CHALK_WORD)
		ArenaControls.dress_dark(_chalk)
		for state: String in ["normal", "hover", "pressed"]:
			_boxes[state] = _chalk.get_theme_stylebox(state)
		_word = _chalk.get_theme_color("font_color")
		_word_lit = _chalk.get_theme_color("font_hover_color")
		_fit()
		add_child(_chalk)
		_show()

	## Leans the chalk button while Hyde has the table; a tag drawn as a tag stays upright.
	func lean(on: bool) -> void:
		if _chalk != null:
			_chalk.lean(on)
			# Every box the tag holds, not only the one showing, so a box shown later leans too.
			for box: StyleBoxFlat in _boxes.values():
				box.skew = _chalk.skew()
			_fit()

	## True if `point` (in the tag's own space) is on it: a leaning button's box as drawn.
	func _has_point(point: Vector2) -> bool:
		if _chalk != null:
			return _chalk._has_point(point)
		return Rect2(Vector2.ZERO, size).has_point(point)

	## How far the drawn box reaches past the tag's right edge: a leaning top corner's shift.
	func reach() -> float:
		if _chalk == null:
			return 0.0
		var corners := _chalk.corners(Rect2(Vector2.ZERO, size))
		var furthest := 0.0
		for corner: Vector2 in corners:
			furthest = maxf(furthest, corner.x)
		return furthest - size.x

	# The tag and its button as wide as the word in its present face needs (Hyde's is heavier).
	func _fit() -> void:
		size = Vector2(maxf(CHALK_BOX.x, _chalk.get_minimum_size().x), CHALK_BOX.y)
		_chalk.size = size

	func _show() -> void:
		if _chalk != null:
			var state := "pressed" if held else ("hover" if lit else "normal")
			_chalk.add_theme_stylebox_override("normal", _boxes[state])
			_chalk.add_theme_color_override("font_color", _word_lit if lit or held else _word)
		queue_redraw()

	func _draw() -> void:
		if _chalk != null:
			return
		var top := (HIT - HEIGHT) * 0.5 + (LOWER if held else 0.0)
		draw_rect(Rect2(0.0, top, size.x, HEIGHT), MenuStyle.VEIL)
		var middle := Vector2(size.x * 0.5, top + HEIGHT * 0.5)
		MenuStyle.draw_label(self, middle, words, MenuStyle.Style.TAG,
				Palette.HOT if lit else Palette.CHALK_2)
		var half := MenuStyle.width(MenuStyle.Style.TAG, words) * 0.5
		var from := Vector2(middle.x - half, middle.y + RULE_DROP)
		var to := Vector2(middle.x + half, middle.y + RULE_DROP)
		if lit:
			MenuStyle.draw_rule(self, from, to)
		else:
			MenuStyle.draw_quiet_rule(self, from, to)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	for key: String in [HELP_WORDS, SETTINGS_WORDS]:
		var tag := Tag.new(key)
		_tags.append(tag)
		add_child(tag)
	_lay_out()


## Draws the pair as the arena's chalk buttons, in the same corner and order.
func chalk() -> void:
	for tag: Tag in _tags:
		tag.chalk()
	_lay_out()


## Leans the pair's chalk buttons (Hyde has the table) or stands them upright.
func lean(on: bool) -> void:
	for tag: Tag in _tags:
		tag.lean(on)
	_lay_out()


# Help, then Settings at the right; the drawn tag or button EDGE from the top and right edges,
# a leaning button's from its furthest corner.
func _lay_out() -> void:
	var width := _tags[0].size.x + GAP + _tags[1].size.x
	_tags[1].position = Vector2(width - _tags[1].size.x, 0.0)
	var high := _tags[0].size.y
	var out := EDGE - (HIT - HEIGHT) * 0.5 if high == HIT else EDGE
	var right := EDGE + _tags[1].reach()
	offset_left = -right - width
	offset_right = -right
	offset_top = out
	offset_bottom = out + high


func _ready() -> void:
	# For a still: the sheet or the book open over the screen, or a tag as under the pointer.
	if Shot.has_arg("settings"):
		_open_sheet_for_still.call_deferred()
	elif Shot.has_arg("book"):
		open_help.call_deferred()
	elif Shot.has_arg("tag"):
		_tags[0 if Shot.arg("tag") == "help" else 1].lit = true


## Opens the settings sheet over the screen, unless one is open already, closing a help book
## open over it first. Returns it, or null.
func open_sheet() -> SettingsSheet:
	if SettingsSheet.is_open() or get_parent() == null:
		return null
	var book := _open_book()
	if book != null:
		book.close()
	var light: Color = accent.call() if accent is Callable else accent
	var sheet := SettingsSheet.open(get_parent(), light)
	_rest()
	opened.emit(sheet)
	return sheet


## Opens the help book: the screen's own, or the pair's; or closes it when it is open. True if
## it opened or closed; false while the sheet is open, or the screen will not have it open now.
func open_help() -> bool:
	if SettingsSheet.is_open():
		return false
	var book := _open_book()
	if book != null:
		book.close()
	elif help.is_valid():
		if not help.call():
			return false
	elif _book == null:
		return false
	else:
		_book.open(1, book_hyde, book_dials)
	_rest()
	return true


## A key, as the pair takes it: F1 opens the book, F2 the sheet. True if it did.
func take_key(event: InputEvent) -> bool:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return false
	if key.keycode == HELP_KEY:
		return open_help()
	if key.keycode == SETTINGS_KEY:
		return open_sheet() != null
	return false


## A press or a release of the pointer, in the window's coordinates, as the pair takes it: a
## left press on a tag holds it down, and its release there opens what it names. True if the
## pair took it.
func take_click(event: InputEvent) -> bool:
	var button := event as InputEventMouseButton
	if button == null or button.button_index != MOUSE_BUTTON_LEFT:
		return false
	var tag := _tag_at(button.position)
	if button.pressed:
		if tag == null or _covered():
			return false
		tag.held = true
		return true
	var was := _held()
	for each: Tag in _tags:
		each.held = false
	if was == null:
		return false
	if was == tag:
		if tag == _tags[0]:
			open_help()
		else:
			open_sheet()
	return true


# Before the screen's own `_input` (which comes before the GUI) and `_unhandled_input`, so no
# screen takes F1, F2 or a click on a tag first. While the sheet is open, the sheet takes
# every key and click before the pair does.
func _input(event: InputEvent) -> void:
	if is_visible_in_tree() and (take_key(event) or take_click(event)):
		get_viewport().set_input_as_handled()


# True while the sheet lies open over the screen: a click on a tag is then the sheet's.
func _covered() -> bool:
	return SettingsSheet.is_open()


# The help book lying open over the screen, the pair's or the screen's own, or null.
func _open_book() -> HelpBook:
	if _book != null:
		return _book if _book.is_open() else null
	if get_parent() == null:
		return null
	for book: Node in get_parent().find_children("", "HelpBook", true, false):
		if (book as HelpBook).is_open():
			return book
	return null


# For a still: the sheet open, with the Web's rows when `--web` is given.
func _open_sheet_for_still() -> void:
	var sheet := open_sheet()
	if sheet != null and Shot.has_arg("web"):
		sheet.show_web_rows()


func _tag_at(point: Vector2) -> Tag:
	for tag: Tag in _tags:
		if tag._has_point(tag.get_global_transform().affine_inverse() * point):
			return tag
	return null


func _held() -> Tag:
	for tag: Tag in _tags:
		if tag.held:
			return tag
	return null


# Once a sheet or a book is open over it, no tag is lit or held.
func _rest() -> void:
	for tag: Tag in _tags:
		tag.lit = false
		tag.held = false
