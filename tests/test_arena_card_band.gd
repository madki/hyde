extends "res://tests/case.gd"
## A Factor's band names the other man's face for it, and turns with the card; a Root has none.
## What every Factor does fits above its band.


func test_the_band_names_the_other_face_and_turns_with_the_table() -> void:
	var run := Rules.new_run({}, 7)
	for key: String in RulesConfig.FACTORS:
		var c := RulesCard.make(0, key)
		var card := ArenaCard.new()
		card.show_entry(RulesView.entry(run, c, "jekyll").merged({"id": 1}), false)
		eq(card._band_name.text, RulesConfig.factor_ink(key), "%s on Jekyll's table" % key)
		ok(card._band.visible, "%s has a band" % key)
		card.show_entry(RulesView.entry(run, c, "hyde").merged({"id": 1}), true)
		eq(card._band_name.text, RulesConfig.factor_paper(key).to_upper(), "%s on Hyde's table" % key)
		card.free()


func test_a_root_has_no_band() -> void:
	var run := Rules.new_run({}, 7)
	for ink: bool in [false, true]:
		var card := ArenaCard.new()
		card.show_entry(RulesView.entry(run, RulesCard.make(0, "lamp", ink), "jekyll").merged({"id": 1}), false)
		ok(not card._band.visible and card._band_name.text == "", "a Root has no band")
		card.free()


func test_what_a_factor_does_fits_above_its_band() -> void:
	var run := Rules.new_run({}, 7)
	for key: String in RulesConfig.FACTORS:
		for stance: String in ["jekyll", "hyde"]:
			var card := ArenaCard.new()
			card.show_entry(RulesView.entry(run, RulesCard.make(0, key), stance).merged({"id": 1}), stance == "hyde")
			var size: int = card._text.get_theme_font_size("font_size")
			# As the label lays it out: its lines, closed up by its line spacing.
			var lines := card._text.get_line_count()
			var high := lines * card._text.get_line_height() \
					+ (lines - 1) * card._text.get_theme_constant("line_spacing")
			ok(lines >= 1 and high <= card._text.size.y, "%s (%s) fits: %d lines, %.0f in %.0f at %d" % [key, stance, lines, high,
					card._text.size.y, size])
			card.free()
