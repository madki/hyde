extends "res://tests/case.gd"
## The arena's chalk buttons lean while Hyde has the table, and clicks land on the box as drawn.


func test_an_upright_button_takes_clicks_on_its_rectangle() -> void:
	var button := ChalkButton.new()
	button.size = Vector2(168.0, 44.0)
	ok(button._has_point(Vector2(1.0, 1.0)), "its top left corner")
	ok(button._has_point(Vector2(167.0, 43.0)), "its bottom right corner")
	ok(not button._has_point(Vector2(170.0, 22.0)), "not past its right edge")
	button.free()


func test_a_leaning_button_takes_clicks_on_its_parallelogram() -> void:
	var button := ChalkButton.new()
	button.size = Vector2(168.0, 44.0)
	button.lean(true)
	var shift := ChalkButton.SLANT * 22.0
	ok(button._has_point(Vector2(168.0 + shift - 1.0, 1.0)), "past the top right corner, as the top leans right")
	ok(not button._has_point(Vector2(shift - 1.0, 1.0)), "not at the top left, which leans away")
	ok(button._has_point(Vector2(-shift + 1.0, 43.0)), "before the bottom left corner, as the bottom leans left")
	ok(not button._has_point(Vector2(168.0 - shift + 1.0, 43.0)), "not at the bottom right, which leans away")
	ok(button._has_point(Vector2(84.0, 22.0)), "its middle")
	button.free()


func test_play_and_discard_lean_while_hyde_has_the_table() -> void:
	var controls := ArenaControls.new()
	var table := RulesView.table(Rules.new_run({}, 1))
	controls.show_table(table, 1)
	ok(not controls._play.leaning and not controls._discard.leaning, "upright for Jekyll")
	table.stance = "hyde"
	controls.show_table(table, 1)
	ok(controls._play.leaning and controls._discard.leaning, "leaning for Hyde")
	for button: ChalkButton in [controls._play, controls._discard]:
		var box := button.get_theme_stylebox("normal") as StyleBoxFlat
		ok(is_equal_approx(box.skew.x, ChalkButton.SLANT), "its box leans")
		ok(button.get_theme_font("font") == button.leaning_face, "its word leans")
	controls.free()
