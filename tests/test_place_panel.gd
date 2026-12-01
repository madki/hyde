extends "res://tests/case.gd"
## The menus' list: the row marked as the way forward is drawn as the plate, which shows the
## row's state (chosen, held, at rest, cannot be taken) as keys and the pointer move the
## selection; a click is taken when it is let go over the row it went down on. The tests have
## no running tree: the pointer is given to the panel's gui input, keys as the panel's own
## methods.


func _panel(rows: Array) -> PlacePanel:
	var panel := PlacePanel.new()
	panel.size.x = 400.0
	panel.set_rows(rows, false)
	return panel


func _free(panel: PlacePanel) -> void:
	# Never on a screen: its list was not taken in.
	panel._list.free()
	panel.free()


func _click(panel: PlacePanel, down: bool, row: int) -> void:
	var b := InputEventMouseButton.new()
	b.button_index = MOUSE_BUTTON_LEFT
	b.pressed = down
	b.position = panel._row_rect(row).get_center()
	panel._gui_input(b)


func test_the_forward_row_is_a_plate_that_shows_the_rows_state() -> void:
	var panel := _panel([{text = "Begin", forward = true}, {text = "How to play"}, {text = "Settings"}])
	ok(panel._plate != null, "the forward row is drawn as a plate")
	eq(panel._plate.text, "Begin", "with the row's words")
	eq(panel._plate.focus_mode, Control.FOCUS_NONE, "the plate takes no focus: the panel has the keys")
	eq(panel.selected(), 0, "the plate is chosen first")
	eq(panel._plate.state(), MenuPlate.State.CHOSEN, "and looks chosen")
	panel.move_selection(1)
	eq(panel._plate.state(), MenuPlate.State.REST, "at rest once Down moves off it")
	panel.move_selection(-1)
	eq(panel._plate.state(), MenuPlate.State.CHOSEN, "chosen again by Up")
	ok(panel._heights[0] > panel._heights[1], "the plate's row is taller than a row")
	_free(panel)


func test_a_click_is_taken_when_let_go_over_its_row() -> void:
	var panel := _panel([{text = "Begin", forward = true}, {text = "How to play"}, {text = "Quit"}])
	var chosen: Array[int] = []
	panel.row_chosen.connect(func(i: int) -> void: chosen.append(i))
	_click(panel, true, 0)
	eq(panel._plate.state(), MenuPlate.State.HELD, "the plate is held while the button is down")
	eq(chosen.size(), 0, "nothing is taken yet")
	_click(panel, false, 0)
	eq(chosen, [0] as Array[int], "taken on letting go over it")
	eq(panel._plate.state(), MenuPlate.State.CHOSEN, "chosen again once let go")
	_click(panel, true, 2)
	eq(panel.selected(), 2, "a click chooses the row it goes down on")
	ok(panel._is_held(2), "and holds it")
	_click(panel, false, 1)
	eq(chosen.size(), 1, "letting go over another row takes nothing")
	_free(panel)


func test_a_forward_row_that_cannot_be_taken_is_a_plate_that_cannot_be_pressed() -> void:
	var panel := _panel([{text = "Begin", forward = true, enabled = false}, {text = "Quit"}])
	eq(panel._plate.state(), MenuPlate.State.OFF, "the plate cannot be pressed")
	eq(panel.selected(), 1, "the selection starts on a row that can be taken")
	panel.set_rows([{text = "How to play"}, {text = "Quit"}])
	ok(panel._plate == null, "no forward row, no plate")
	_free(panel)
