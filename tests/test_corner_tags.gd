extends "res://tests/case.gd"
## The corner's pair over a screen that takes Escape itself, as the table does (Escape puts the
## held cards back): F2 opens the settings sheet, Escape closes it and leaves the cards held;
## with the sheet closed, Escape is the screen's again. F1 opens the help book, and while it is
## open the pair lets F1 pass to it. The tests have no running tree, so a key is given as the
## window gives it: to the open sheet's input, else to the pair's, else to the screen's
## unhandled input. (The table itself is not made here: a new one gives up the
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


func test_f1_opens_the_help_book_and_then_lets_f1_pass_to_it() -> void:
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
	ok(not _pair.take_key(key), "with the book open, F1 is left to the book")
	book.close()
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
