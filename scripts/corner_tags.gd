class_name CornerTags
extends Control
## Help and Settings: a pair of tags in a screen's top-right corner, drawn with MenuStyle.
## Help opens the help book (HelpBook), Settings the settings sheet (SettingsSheet); F1 and F2
## do the same from anywhere on the screen. The pair looks the same on every screen, whoever
## has the table.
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


## A tag: its word in capitals on a patch of veil, a quiet rule under the word.
class Tag:
	extends Control

	var words := ""
	var lit := false:
		set(value):
			if value != lit:
				lit = value
				queue_redraw()
	var held := false:
		set(value):
			if value != held:
				held = value
				queue_redraw()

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

	func _draw() -> void:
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
	# Help, then Settings at the right.
	var width := _tags[0].size.x + GAP + _tags[1].size.x
	_tags[1].position = Vector2(width - _tags[1].size.x, 0.0)
	var out := EDGE - (HIT - HEIGHT) * 0.5
	offset_left = -EDGE - width
	offset_right = -EDGE
	offset_top = out
	offset_bottom = out + HIT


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
		if tag.get_global_rect().has_point(point):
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
