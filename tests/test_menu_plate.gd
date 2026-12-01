extends "res://tests/case.gd"
## The menus' plate: its four states by pointer and keys, when it is pressed, and that its
## tails move over time, or at once with Reduce flashes on. Events are given to the plate as
## the window gives them: entering and leaving, focus, and its gui input.


func _plate(words := "Begin") -> MenuPlate:
	var plate := MenuPlate.new()
	plate.text = words
	return plate


func _click(plate: MenuPlate, down: bool, at := Vector2(20.0, 20.0)) -> void:
	var b := InputEventMouseButton.new()
	b.button_index = MOUSE_BUTTON_LEFT
	b.pressed = down
	b.position = at
	plate._gui_input(b)


func _key(plate: MenuPlate, code: Key, down: bool) -> void:
	var k := InputEventKey.new()
	k.keycode = code
	k.physical_keycode = code
	k.pressed = down
	plate._gui_input(k)


func test_the_pointer_chooses_holds_and_presses_it() -> void:
	var plate := _plate()
	var presses := [0]
	plate.pressed.connect(func() -> void: presses[0] += 1)
	eq(plate.state(), MenuPlate.State.REST, "at rest at first")
	plate.notification(Control.NOTIFICATION_MOUSE_ENTER)
	eq(plate.state(), MenuPlate.State.CHOSEN, "hover chooses it")
	_click(plate, true)
	eq(plate.state(), MenuPlate.State.HELD, "held while the button is down")
	eq(presses[0], 0, "not pressed yet")
	_click(plate, false)
	eq(plate.state(), MenuPlate.State.CHOSEN, "chosen again once let go")
	eq(presses[0], 1, "pressed on letting go over it")
	_click(plate, true)
	var away := InputEventMouseMotion.new()
	away.position = Vector2(-40.0, 20.0)
	plate._gui_input(away)
	eq(plate.state(), MenuPlate.State.REST, "dragged off, it lets go of the look")
	_click(plate, false, away.position)
	eq(presses[0], 1, "and letting go off it does not press it")
	plate.free()


func test_focus_chooses_it_and_enter_presses_it() -> void:
	var plate := _plate()
	var presses := [0]
	plate.pressed.connect(func() -> void: presses[0] += 1)
	plate.notification(Control.NOTIFICATION_FOCUS_ENTER)
	eq(plate.state(), MenuPlate.State.CHOSEN, "focus chooses it, as hover does")
	_key(plate, KEY_ENTER, true)
	eq(plate.state(), MenuPlate.State.HELD, "held while Enter is down")
	_key(plate, KEY_ENTER, false)
	eq(presses[0], 1, "Enter presses it")
	eq(plate.state(), MenuPlate.State.CHOSEN, "still chosen")
	_key(plate, KEY_A, true)
	_key(plate, KEY_A, false)
	eq(presses[0], 1, "another key does not")
	plate.notification(Control.NOTIFICATION_FOCUS_EXIT)
	eq(plate.state(), MenuPlate.State.REST, "at rest once focus leaves")
	plate.free()


func test_a_plate_that_cannot_be_pressed() -> void:
	var plate := _plate()
	var presses := [0]
	plate.pressed.connect(func() -> void: presses[0] += 1)
	plate.disabled = true
	eq(plate.state(), MenuPlate.State.OFF, "it shows it cannot be pressed")
	eq(plate.focus_mode, Control.FOCUS_NONE, "and takes no focus")
	plate.notification(Control.NOTIFICATION_MOUSE_ENTER)
	_click(plate, true)
	_click(plate, false)
	_key(plate, KEY_ENTER, true)
	_key(plate, KEY_ENTER, false)
	plate.press()
	eq(presses[0], 0, "nothing presses it")
	eq(plate.state(), MenuPlate.State.OFF, "nor chooses it")
	eq(plate.tail_reach(), 0.0, "it has no tails")
	plate.disabled = false
	eq(plate.state(), MenuPlate.State.CHOSEN, "pressable again, and the pointer is still over it")
	plate.free()


func test_it_is_wide_enough_for_its_words() -> void:
	var plate := _plate("Go")
	eq(plate.get_minimum_size(), Vector2(230.0, 48.0), "a short word: 230 by 48")
	plate.text = "Close the journal and go back to the street"
	ok(plate.get_minimum_size().x > 230.0, "a long label widens it")
	plate.free()


## (The motion itself needs a running tree, which the tests do not have: the plate's bench
## shows it with `--probe`.)
func test_tails_change_at_once_with_flashes_reduced() -> void:
	var was: bool = ArenaPace.reduce_flashes
	var plate := _plate()
	ArenaPace.reduce_flashes = true
	eq(plate.tail_reach(), MenuPlate.TAIL_REST, "at rest the tails reach 26 px")
	plate.notification(Control.NOTIFICATION_MOUSE_ENTER)
	eq(plate.tail_reach(), MenuPlate.TAIL_CHOSEN, "with flashes reduced they are at 52 px at once")
	_click(plate, true)
	eq(plate.tail_reach(), MenuPlate.TAIL_HELD, "and at 8 px at once when held")
	ArenaPace.reduce_flashes = was
	plate.free()


func test_a_plate_has_its_band_unless_told_otherwise() -> void:
	var plate := _plate()
	ok(plate.banded, "a plate is banded by default")
	plate.banded = false
	plate.notification(Control.NOTIFICATION_MOUSE_ENTER)
	_click(plate, true)
	eq(plate.state(), MenuPlate.State.HELD, "with no band it is still held while the button is down")
	eq(plate.tail_reach(), MenuPlate.TAIL_HELD, "and shows it by its tails drawn in")
	plate.free()
