extends "res://tests/case.gd"
## The corner's pair over a screen that takes Escape itself, as the table does (Escape puts the
## held cards back): F2 opens the settings sheet, Escape closes it and leaves the cards held;
## with the sheet closed, Escape is the screen's again. F1 opens the help book, and while it is
## open F1 closes it. While a book is open, the pair's own or the screen's, Settings (by F2 or
## a click) closes it and opens the sheet, and Help closes it. The tests have no running tree,
## so a key is given as the window gives it: to the open sheet's input, else to the pair's,
## else to the screen's unhandled input. (The table itself is not made here: a new one gives up the
## kept run.)


## A screen with a hand: 1 to 9 hold a card, Escape puts them all back, as on the table.
class Screen:
	extends Control
	var held: Array[int] = []

	func _unhandled_input(event: InputEvent) -> void:
		var key := event as InputEventKey
		if not key or not key.pressed or key.echo:
			return
		if key.keycode == KEY_ESCAPE:
			held.clear()
		elif key.keycode >= KEY_1 and key.keycode <= KEY_9:
			held.append(key.keycode - KEY_1)


var _screen: Screen
var _pair: CornerTags
var _sheet: SettingsSheet


func _give(event: InputEventKey) -> void:
	if SettingsSheet.is_open():
		_sheet._input(event) # every key pressed is the open sheet's
	elif not _pair.take_key(event):
		_screen._unhandled_input(event)


func _press(code: Key) -> void:
	for pressed: bool in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.pressed = pressed
		_give(key)


func test_f2_opens_the_sheet_and_escape_closes_it_with_the_cards_still_held() -> void:
	_screen = Screen.new()
	_pair = CornerTags.add_to(_screen, Palette.JEKYLL)
	_pair.opened.connect(func(sheet: SettingsSheet) -> void: _sheet = sheet)
	_press(KEY_1)
	_press(KEY_2)
	eq(_screen.held, [0, 1] as Array[int], "two cards are held")
	ok(not SettingsSheet.is_open(), "no sheet at first")
	_press(KEY_F2)
	ok(SettingsSheet.is_open(), "F2 opens the sheet")
	ok(_sheet != null and _sheet.get_parent() == _screen, "over the screen")
	_press(KEY_3)
	_press(KEY_ESCAPE)
	ok(not SettingsSheet.is_open(), "Escape closes it")
	eq(_screen.held, [0, 1] as Array[int], "and the cards are held as they were")
	_press(KEY_ESCAPE)
	ok(_screen.held.is_empty(), "with the sheet closed, Escape puts the cards back")
	_pair.open_sheet()
	ok(SettingsSheet.is_open(), "Settings opens the sheet")
	ok(_pair.open_sheet() == null, "and no second one over it")
	_press(KEY_ESCAPE)
	ok(not SettingsSheet.is_open(), "Escape closes that one too")
	_screen.free()


func test_f1_opens_the_help_book_and_f1_closes_it() -> void:
	_screen = Screen.new()
	_pair = CornerTags.add_to(_screen, Palette.JEKYLL)
	var book: HelpBook = _screen.get_child(0)
	ok(_screen.get_child(1) == _pair, "the pair's own book lies under the pair")
	ok(not book.is_open(), "no book at first")
	var key := InputEventKey.new()
	key.keycode = KEY_F1
	key.pressed = true
	ok(_pair.take_key(key), "F1 is the pair's")
	ok(book.is_open(), "and opens the book")
	ok(_pair.take_key(key), "with the book open, F1 is the pair's too")
	ok(not book.is_open(), "and closes the book")
	key.keycode = KEY_F2
	ok(_pair.take_key(key), "F2 is the pair's")
	key.keycode = KEY_F1
	ok(not _pair.take_key(key), "and with the sheet open, F1 opens no book")
	for sheet: Node in _screen.get_children():
		if sheet is SettingsSheet:
			sheet.close()
	_screen.free()


func test_the_screens_own_book_is_opened_instead() -> void:
	_screen = Screen.new()
	var asked := [0]
	_pair = CornerTags.add_to(_screen, Palette.JEKYLL, false, null,
			func() -> bool:
				asked[0] += 1
				return true)
	eq(_screen.get_child_count(), 1, "no book of the pair's")
	ok(_pair.open_help(), "Help opens the screen's own book")
	eq(asked[0], 1, "once")
	_screen.free()


# A click on the pair's tag (0 Help, 1 Settings): a press and a release over it. True if the
# pair took both.
func _click(tag: int) -> bool:
	var at: Vector2 = _pair._tags[tag].get_global_rect().get_center()
	var took := true
	for pressed: bool in [true, false]:
		var button := InputEventMouseButton.new()
		button.button_index = MOUSE_BUTTON_LEFT
		button.pressed = pressed
		button.position = at
		took = _pair.take_click(button) and took
	return took


func _close_sheets() -> void:
	for sheet: Node in _screen.find_children("", "SettingsSheet", true, false):
		sheet.close()


# Settings over an open book, by F2 and by a click, and Help over it: the same whichever
# book it is.
func _check_over_the_book(book: HelpBook, which: String) -> void:
	ok(_pair.open_help() and book.is_open(), which + ": Help opens the book")
	_press(KEY_F2)
	ok(not book.is_open(), which + ": F2 closes the book")
	ok(SettingsSheet.is_open(), which + ": and opens the sheet")
	_close_sheets()
	ok(_pair.open_help() and book.is_open(), which + ": the book again")
	ok(_click(1), which + ": a click on Settings is the pair's")
	ok(not book.is_open(), which + ": and closes the book")
	ok(SettingsSheet.is_open(), which + ": and opens the sheet")
	_close_sheets()
	ok(not SettingsSheet.is_open(), which + ": the sheet is closed")
	ok(_pair.open_help() and book.is_open(), which + ": the book once more")
	ok(_click(0), which + ": a click on Help is the pair's")
	ok(not book.is_open(), which + ": and closes the book")
	ok(not SettingsSheet.is_open(), which + ": and opens no sheet")
	ok(_pair.open_help() and book.is_open(), which + ": and the book a last time")
	_press(KEY_F1)
	ok(not book.is_open(), which + ": F1 closes it")


func test_settings_over_the_pairs_own_book_closes_it_and_opens_the_sheet() -> void:
	_screen = Screen.new()
	_pair = CornerTags.add_to(_screen, Palette.JEKYLL)
	_pair.opened.connect(func(sheet: SettingsSheet) -> void: _sheet = sheet)
	_check_over_the_book(_screen.get_child(0), "the pair's book")
	_screen.free()


func test_settings_over_the_screens_own_book_closes_it_and_opens_the_sheet() -> void:
	# As in the arena: the book lies deeper in the screen, and the screen opens it.
	_screen = Screen.new()
	var views := Control.new()
	var book := HelpBook.new()
	views.add_child(book)
	_screen.add_child(views)
	_pair = CornerTags.add_to(_screen, Palette.JEKYLL, false, null,
			func() -> bool:
				book.open()
				return true)
	_pair.opened.connect(func(sheet: SettingsSheet) -> void: _sheet = sheet)
	_check_over_the_book(book, "the screen's book")
	_screen.free()


# The chalk button the pair's tag `tag` (0 Help, 1 Settings) is drawn as, or null.
func _chalk_of(tag: int) -> ChalkButton:
	for child: Node in _pair._tags[tag].get_children():
		if child is ChalkButton:
			return child
	return null


func test_on_the_arena_the_pair_is_two_chalk_buttons_that_lean_with_the_table() -> void:
	_screen = Screen.new()
	_pair = CornerTags.add_to(_screen, Palette.JEKYLL, false, null, func() -> bool: return true)
	ok(_chalk_of(0) == null and _chalk_of(1) == null, "elsewhere the pair is two tags")
	_pair.chalk()
	var help := _chalk_of(0)
	var settings := _chalk_of(1)
	ok(help != null and settings != null, "on the arena, two chalk buttons")
	eq(help.text, Text.say(CornerTags.HELP_WORDS), "Help")
	eq(settings.text, Text.say(CornerTags.SETTINGS_WORDS), "and Settings")
	eq(help.mouse_filter, Control.MOUSE_FILTER_IGNORE, "the buttons take no pointer: the pair does")
	for tag: CornerTags.Tag in _pair._tags:
		eq(tag.size.y, CornerTags.CHALK_BOX.y, "each the height of Hint")
		ok(tag.size.x >= CornerTags.CHALK_BOX.x, "and at least its width")
	var left := _pair._tags[0].get_global_rect()
	var right := _pair._tags[1].get_global_rect()
	ok(left.end.x < right.position.x, "Help, then Settings at the right")
	eq(right.position.x - left.end.x, CornerTags.GAP, "GAP apart")
	eq(left.position.y, CornerTags.EDGE, "EDGE from the top")
	eq(_pair.offset_right, -CornerTags.EDGE, "and from the right edge")
	eq(right.end.x - left.position.x, _pair.offset_right - _pair.offset_left, "the pair spans its two")
	# Veil fill and a chalk edge at rest, never filled; hot under the pointer; lower held down.
	var rest := help.get_theme_stylebox("normal") as StyleBoxFlat
	eq(rest.bg_color, MenuStyle.VEIL, "a veil fill")
	eq(rest.border_color, Palette.CHALK_2, "a CHALK_2 edge")
	_pair._tags[0].lit = true
	var lit := help.get_theme_stylebox("normal") as StyleBoxFlat
	eq(lit.border_color, Palette.HOT, "under the pointer the edge is hot")
	eq(help.get_theme_color("font_color"), Palette.HOT, "and the word")
	eq(lit.bg_color, MenuStyle.VEIL, "and it is not filled")
	_pair._tags[0].held = true
	ok((help.get_theme_stylebox("normal") as StyleBoxFlat).expand_margin_bottom > 0.0, "held, it is lower")
	_pair._rest()
	ok(help.get_theme_stylebox("normal") == rest, "at rest again")
	ok(not help.leaning and not settings.leaning, "upright while Jekyll has the table")
	_pair.lean(true)
	ok(help.leaning and settings.leaning, "leaning while Hyde has it")
	ok((help.get_theme_stylebox("hover") as StyleBoxFlat).skew.x > 0.0, "boxes and all")
	# Leaning, Settings' furthest corner (its heavier word may widen it) keeps EDGE from the right.
	var tag: CornerTags.Tag = _pair._tags[1]
	var furthest := -INF
	for corner: Vector2 in settings.corners(Rect2(tag.position, tag.size)):
		furthest = maxf(furthest, corner.x)
	ok(tag.reach() > 0.0, "the leaning top corner reaches past the box")
	eq(_pair.offset_left + furthest, _pair.offset_right + tag.reach(), "the pair is laid by it")
	eq(_pair.offset_right + tag.reach(), -CornerTags.EDGE, "EDGE from the right edge")
	eq(settings.size.x, tag.size.x, "the button no wider than its tag")
	_pair.lean(false)
	ok(not help.leaning and not settings.leaning, "upright again")
	eq(_pair.offset_right, -CornerTags.EDGE, "and laid as before")
	# The table changes hands under the pointer: the rest box shown after leans as the word.
	_pair._tags[0].lit = true
	_pair.lean(true)
	_pair._tags[0].lit = false
	eq((help.get_theme_stylebox("normal") as StyleBoxFlat).skew, help.skew(), "leant while lit, the rest box leans")
	ok(help.skew().x > 0.0, "and it is a lean")
	_pair._tags[0].held = true
	_pair.lean(false)
	_pair._tags[0].held = false
	eq((help.get_theme_stylebox("normal") as StyleBoxFlat).skew, Vector2.ZERO, "stood up while held, the rest box stands")
	# Leaning, a click finds the box as drawn: past the tag's rect at the top right, not at the
	# bottom right.
	_pair.lean(true)
	var box := _pair._tags[1].get_global_rect()
	var top_right := Vector2(box.end.x + 1.0, box.position.y + 1.0)
	var foot_right := Vector2(box.end.x - 1.0, box.end.y - 1.0)
	ok(_pair._tag_at(top_right) == _pair._tags[1], "the leaning top corner is Settings'")
	ok(_pair._tag_at(foot_right) == null, "the cut-away foot is not")
	_pair.lean(false)
	# The same keys and clicks as the tags.
	_pair.opened.connect(func(sheet: SettingsSheet) -> void: _sheet = sheet)
	ok(_click(1), "a click on Settings is the pair's")
	ok(SettingsSheet.is_open(), "and opens the sheet")
	_close_sheets()
	_press(KEY_F2)
	ok(SettingsSheet.is_open(), "F2 opens it too")
	_close_sheets()
	_screen.free()
