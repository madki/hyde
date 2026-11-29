extends "res://tests/case.gd"
## The arena's views and Shift and Tab: neither opens anything, and the hand's card notes open
## whichever is held. The pointer that leaves the window, or may have with its focus, is not
## followed until it moves again.


func _key(code: Key, pressed: bool) -> InputEventKey:
	var key := InputEventKey.new()
	key.keycode = code
	key.pressed = pressed
	key.shift_pressed = code == KEY_SHIFT and pressed
	return key


func test_shift_and_tab_are_keys_that_do_nothing() -> void:
	ok(ArenaBeats.INERT_KEYS == [KEY_SHIFT, KEY_TAB], "Shift and Tab are the keys that do nothing")


func test_losing_focus_the_pointer_is_not_here_until_it_moves() -> void:
	for what: int in [Node.NOTIFICATION_APPLICATION_FOCUS_OUT, Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		var views := ArenaViews.new()
		views.notification(what)
		ok(not views._pointer_here, "the pointer may leave unseen: it is not here until it moves")
		views._on_window_input(InputEventMouseMotion.new())
		ok(views._pointer_here, "the pointer that moves is here again")
		views.free()


func test_the_pointer_leaving_the_window_is_not_here() -> void:
	var views := ArenaViews.new()
	views.notification(Node.NOTIFICATION_WM_MOUSE_EXIT)
	ok(not views._pointer_here, "the pointer left")
	views.notification(Node.NOTIFICATION_WM_MOUSE_ENTER)
	ok(views._pointer_here, "the pointer came back")
	views.free()


# A hand on a page at play, nothing moving.
func _hand() -> ArenaHand:
	var page := GDScript.new()
	page.source_code = "extends Control\nfunc run() -> void:\n\tpass\nfunc is_idle() -> bool:\n\treturn true\n"
	page.reload()
	var arena := Control.new()
	arena.set_script(page)
	var hand := ArenaHand.new()
	arena.add_child(hand)
	hand._table = {"phase": "play"}
	return hand


func test_the_hand_s_notes_open_while_shift_or_tab_is_held() -> void:
	var views := ArenaViews.new()
	var hand := _hand()
	ok(hand._note_ok(), "a note may open while no key is held")
	for code: Key in [KEY_SHIFT, KEY_TAB]:
		views._on_window_input(_key(code, true))
		Input.parse_input_event(_key(code, true))
		ok(hand._note_ok(), "%s held leaves the notes free" % OS.get_keycode_string(code))
		views._on_window_input(_key(code, false))
		Input.parse_input_event(_key(code, false))
	# The note is built when the hand enters the tree, which this one never does.
	hand._note.free()
	hand.get_parent().free()
	views.free()
