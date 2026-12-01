extends "res://tests/case.gd"
## The settings sheet: opened over a screen, worked by key, closed with Escape. The tests have
## no running tree, so the keys are given to the sheet's own input.

const SETTINGS := preload("res://scripts/settings.gd")


func _key(sheet: SettingsSheet, keycode: Key) -> void:
	var press := InputEventKey.new()
	press.keycode = keycode
	press.pressed = true
	sheet._input(press)
	var release := press.duplicate() as InputEventKey
	release.pressed = false
	sheet._input(release)


func test_the_sheet_moves_a_slider_by_key_and_closes_with_escape() -> void:
	var kept: String = SETTINGS.path
	SETTINGS.path = "user://test_settings_sheet_%d.cfg" % Time.get_ticks_usec()
	var flashes := ArenaPace.reduce_flashes
	var settings: Node = SETTINGS.new()
	var screen := Control.new()
	var sheet := SettingsSheet.open(screen)
	sheet.settings = settings
	ok(SettingsSheet.is_open(), "the sheet is open")
	eq(sheet.selected(), SettingsSheet.Row.MUSIC, "it opens on Music")
	_key(sheet, KEY_LEFT)
	_key(sheet, KEY_LEFT)
	eq(settings.music, 80, "Left twice: Music down two steps")
	_key(sheet, KEY_RIGHT)
	eq(settings.music, 90, "Right: a step up")
	sheet.select(SettingsSheet.Row.EFFECTS)
	_key(sheet, KEY_RIGHT)
	eq(settings.effects, 100, "Effects is at the top already")
	_key(sheet, KEY_LEFT)
	eq(settings.effects, 90, "Left on Effects: a step down")
	sheet.select(SettingsSheet.Row.REDUCE_FLASHES)
	_key(sheet, KEY_ENTER)
	eq(settings.reduce_flashes, true, "Enter flips Reduce flashes")
	_key(sheet, KEY_RIGHT)
	eq(settings.reduce_flashes, false, "Right flips it back")
	_key(sheet, KEY_DOWN)
	eq(sheet.selected(), SettingsSheet.Row.STORY, "Down from Reduce flashes: Story")
	eq([sheet.level(SettingsSheet.Row.STORY), sheet.level(SettingsSheet.Row.HOVER_NOTES),
			sheet.level(SettingsSheet.Row.SEND_PLAY)], [1, 1, 1],
			"Story, Hover notes and Send play data are on at first")
	_key(sheet, KEY_ENTER)
	eq(settings.story, false, "Enter turns Story off")
	_key(sheet, KEY_DOWN)
	eq(sheet.selected(), SettingsSheet.Row.HOVER_NOTES, "Down from Story: Hover notes")
	_key(sheet, KEY_LEFT)
	eq(settings.hover_notes, false, "Left turns Hover notes off")
	_key(sheet, KEY_SPACE)
	eq(settings.hover_notes, true, "Space turns it on again")
	_key(sheet, KEY_RIGHT)
	_key(sheet, KEY_DOWN)
	eq(sheet.selected(), SettingsSheet.Row.SEND_PLAY, "Down from Hover notes: Send play data")
	_key(sheet, KEY_ENTER)
	eq(settings.send_play, false, "Enter turns Send play data off")
	_key(sheet, KEY_RIGHT)
	eq(settings.send_play, true, "Right turns it on again")
	_key(sheet, KEY_SPACE)
	eq(settings.send_play, false, "Space turns it off")
	_key(sheet, KEY_DOWN)
	eq(sheet.selected(), SettingsSheet.Row.QUIT, "Down from Send play data: Quit game")
	var again: Node = SETTINGS.new()
	again.read_file()
	eq([again.music, again.effects, again.reduce_flashes, again.story, again.hover_notes,
			again.send_play], [90, 90, false, false, false, false], "each change kept at once")
	again.free()
	var closed := [false]
	sheet.closed.connect(func() -> void: closed[0] = true)
	_key(sheet, KEY_ESCAPE)
	ok(closed[0], "Escape closes the sheet")
	ok(not SettingsSheet.is_open(), "no sheet is open after")
	screen.free()
	settings.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS.path))
	SETTINGS.path = kept
	ArenaPace.reduce_flashes = flashes


func test_quit_game_comes_before_close_and_quits() -> void:
	var settings: Node = SETTINGS.new()
	var screen := Control.new()
	var sheet := SettingsSheet.open(screen)
	sheet.settings = settings
	ok(SettingsSheet.can_quit(), "a desktop build can quit")
	eq([sheet.row_at(3), sheet.row_at(4), sheet.row_at(5), sheet.row_at(6)],
			[SettingsSheet.Row.REDUCE_FLASHES, SettingsSheet.Row.STORY, SettingsSheet.Row.HOVER_NOTES,
			SettingsSheet.Row.SEND_PLAY], "Story, Hover notes and Send play data follow Reduce flashes")
	eq(sheet.row_at(7), SettingsSheet.Row.QUIT, "Quit game is the eighth row")
	eq(sheet.row_at(8), SettingsSheet.Row.CLOSE, "Close is the last")
	eq(sheet.row_at(9), -1, "and nothing after it")
	sheet.select(SettingsSheet.Row.CLOSE)
	_key(sheet, KEY_UP)
	eq(sheet.selected(), SettingsSheet.Row.QUIT, "Up from Close: Quit game")
	var quit := [0]
	sheet.quitting.connect(func() -> void: quit[0] += 1)
	_key(sheet, KEY_LEFT)
	_key(sheet, KEY_RIGHT)
	eq(quit[0], 0, "Left and Right do nothing on it")
	ok(SettingsSheet.is_open(), "and leave the sheet open")
	_key(sheet, KEY_ENTER)
	eq(quit[0], 1, "Enter on Quit game quits")
	_key(sheet, KEY_SPACE)
	eq(quit[0], 2, "so does Space")
	_key(sheet, KEY_ESCAPE)
	screen.free()
	settings.free()


func test_a_still_of_the_webs_rows_leaves_out_quit_game_and_the_game_can_still_quit() -> void:
	var screen := Control.new()
	var sheet := SettingsSheet.open(screen)
	sheet.show_web_rows()
	eq(sheet.row_at(6), SettingsSheet.Row.SEND_PLAY, "Send play data is the seventh row")
	eq(sheet.row_at(7), SettingsSheet.Row.CLOSE, "Close is the eighth")
	eq(sheet.row_at(8), -1, "and nothing after it")
	ok(SettingsSheet.can_quit(), "a desktop build can quit all the same")
	sheet.close()
	screen.free()
