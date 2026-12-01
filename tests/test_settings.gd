extends "res://tests/case.gd"
## The kept settings: the file, the defaults, and the two buses they set.

const SETTINGS := preload("res://scripts/settings.gd")


# Runs `body` with a fresh settings node whose file is a scratch one, then removes the file.
func _with_file(body: Callable) -> void:
	var kept: String = SETTINGS.path
	SETTINGS.path = "user://test_settings_%d.cfg" % Time.get_ticks_usec()
	var flashes := ArenaPace.reduce_flashes
	var s: Node = SETTINGS.new()
	body.call(s)
	s.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS.path))
	SETTINGS.path = kept
	ArenaPace.reduce_flashes = flashes


# Runs `body` with the Music and Effects buses there, making those that are not.
func _with_buses(body: Callable) -> void:
	var made: Array[String] = []
	for bus: String in [SETTINGS.MUSIC_BUS, SETTINGS.EFFECTS_BUS]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
			made.append(bus)
	body.call()
	for bus in made:
		AudioServer.remove_bus(AudioServer.get_bus_index(bus))


func test_the_settings_are_kept_and_read_back() -> void:
	_with_file(func(s: Node) -> void:
		s.set_music(30)
		s.set_effects(70)
		s.set_reduce_flashes(true)
		s.set_story(false)
		s.set_hover_notes(false)
		s.set_send_play(false)
		s.full_screen = true
		s.write_file()
		ok(FileAccess.file_exists(SETTINGS.path), "the settings are written down")
		var again: Node = SETTINGS.new()
		again.read_file()
		eq(again.music, 30, "music read back")
		eq(again.effects, 70, "effects read back")
		eq(again.full_screen, true, "full screen read back")
		eq(again.reduce_flashes, true, "reduce flashes read back")
		eq(again.story, false, "story read back")
		eq(again.hover_notes, false, "hover notes read back")
		eq(again.send_play, false, "send play data read back")
		var file := ConfigFile.new()
		file.load(SETTINGS.path)
		eq([file.get_value("play", "story"), file.get_value("play", "hover_notes"),
				file.get_value("play", "send_play")], [false, false, false],
				"story, hover notes and send play data kept under [play]")
		again.free()
	)


func test_a_missing_or_bad_file_means_the_defaults() -> void:
	_with_file(func(s: Node) -> void:
		s.read_file()
		eq([s.music, s.effects, s.reduce_flashes, s.story, s.hover_notes, s.send_play],
				[100, 100, false, true, true, true],
				"no file: the defaults, Story, Hover notes and Send play data on")
		var f := FileAccess.open(SETTINGS.path, FileAccess.WRITE)
		f.store_string("this is [not a settings file = \n")
		f.close()
		var bad: Node = SETTINGS.new()
		bad.read_file()
		eq([bad.music, bad.effects, bad.full_screen, bad.reduce_flashes, bad.story, bad.hover_notes,
				bad.send_play], [100, 100, false, false, true, true, true], "a bad file: the defaults")
		bad.free()
	)


func test_a_change_is_signalled_and_levels_are_held_in_range() -> void:
	_with_file(func(s: Node) -> void:
		var count := [0]
		s.changed.connect(func() -> void: count[0] += 1)
		s.set_music(140)
		s.set_effects(-5)
		eq([s.music, s.effects], [100, 0], "levels held to 0..100")
		eq(count[0], 2, "each change is signalled")
	)


func test_reduce_flashes_sets_the_pace() -> void:
	_with_file(func(s: Node) -> void:
		s.set_reduce_flashes(true)
		ok(ArenaPace.reduce_flashes, "on")
		s.set_reduce_flashes(false)
		ok(not ArenaPace.reduce_flashes, "off")
	)


func test_story_off_tells_no_entry_but_the_command_line_story_still_does() -> void:
	var settings: Node = Engine.get_main_loop().root.get_node_or_null("Settings")
	ok(settings != null, "the Settings autoload is there")
	if settings == null:
		return
	var kept: bool = settings.story
	settings.story = true
	eq(ArenaStory.on(), not _driven_by_cut_args(), "Story on: as the command line has it")
	settings.story = false
	eq(ArenaStory.on(), Shot.has_arg("story"), "Story off: no entry, unless --story is given")
	settings.story = kept


func test_an_entry_queued_before_story_is_turned_off_is_not_told() -> void:
	var settings: Node = Engine.get_main_loop().root.get_node_or_null("Settings")
	if settings == null or _driven_by_cut_args() or Shot.has_arg("story"):
		ok(false, "needs the Settings autoload and a command line that leaves the story to it")
		return
	var kept: bool = settings.story
	settings.story = true
	var t := ArenaTable.new()
	t.run = Rules.new_run({}, 1)
	t.beats = ArenaBeats.new()
	ArenaStory.add(t, ["night.1"])
	eq(t.beats._queue.size(), 1, "Story on: the night's line is queued")
	settings.story = false
	if t.beats._queue.size() == 1:
		# Told, it would lay a page over the table (and fail here, with no arena).
		await t.beats._queue[0].call.call()
	ok(not t.story_up, "Story turned off meanwhile: the queued entry tells nothing")
	ok(ArenaStory._queued.is_empty() and ArenaStory._queued_in == null, "and the queue is let go")
	t.beats.free()
	settings.story = kept


func test_a_stop_of_the_story_tells_one_line_and_the_others_count_as_told() -> void:
	var settings: Node = Engine.get_main_loop().root.get_node_or_null("Settings")
	if settings == null or _driven_by_cut_args() or Shot.has_arg("story"):
		ok(false, "needs the Settings autoload and a command line that leaves the story to it")
		return
	var kept: bool = settings.story
	var opened := ArenaStory.opened
	settings.story = true
	var t := ArenaTable.new()
	t.run = Rules.new_run({}, 1)
	t.beats = ArenaBeats.new()
	ArenaStory.opened = false
	ArenaStory.night_begins(t, 1)
	eq(ArenaStory._queued, ["opening.1"], "a sitting's first run: the opening's line alone")
	ok("night.1" in ArenaStory.told(t.run), "and the night's line counts as told")
	ArenaStory.add(t, ["arrival"])
	ArenaStory.add(t, ["first_draught"])
	eq(ArenaStory._queued, ["opening.1"], "entries of the same move join it: still one line, the first in the book's order")
	eq(t.beats._queue.size(), 1, "on one page")
	for key: String in ["arrival", "first_draught"]:
		ok(key in ArenaStory.told(t.run), "%s counts as told" % key)
	ArenaStory._queued = []
	ArenaStory._queued_in = null
	var later := ArenaTable.new()
	later.run = Rules.new_run({}, 2)
	later.beats = ArenaBeats.new()
	ArenaStory.night_begins(later, 1)
	eq(ArenaStory._queued, ["night.1"], "a later run of the sitting: the night's line")
	ArenaStory.add(later, ["arrival"])
	ArenaStory.add(later, ["breakout"])
	eq(ArenaStory._queued, ["night.1"], "and the same there")
	ArenaStory._queued = []
	ArenaStory._queued_in = null
	ArenaStory.opened = opened
	for table: ArenaTable in [t, later]:
		table.beats.free()
	settings.story = kept


# True when the command line cuts the story (SceneFlow.CUT_ARGS) and does not give --story.
func _driven_by_cut_args() -> bool:
	if Shot.has_arg("story"):
		return false
	for name: String in SceneFlow.CUT_ARGS:
		if Shot.has_arg(name):
			return true
	return false


func test_music_and_effects_are_two_buses_and_0_mutes() -> void:
	_with_buses(func() -> void:
		_with_file(func(s: Node) -> void:
			var music := AudioServer.get_bus_index(SETTINGS.MUSIC_BUS)
			var effects := AudioServer.get_bus_index(SETTINGS.EFFECTS_BUS)
			ok(music != effects, "two buses")
			s.set_music(0)
			s.set_effects(50)
			ok(AudioServer.is_bus_mute(music), "music at 0 is muted")
			ok(not AudioServer.is_bus_mute(effects), "effects at 50 is heard")
			ok(absf(AudioServer.get_bus_volume_db(effects) - linear_to_db(0.5)) < 0.01, "effects at half")
			s.set_music(100)
			s.set_effects(0)
			ok(not AudioServer.is_bus_mute(music), "music at 100 is heard")
			ok(absf(AudioServer.get_bus_volume_db(music)) < 0.01, "music as made")
			ok(AudioServer.is_bus_mute(effects), "effects at 0 is muted")
		)
	)


func test_the_sounds_play_on_the_effects_bus() -> void:
	var sfx: GDScript = load("res://scripts/sfx.gd")
	eq(sfx.BUS, SETTINGS.EFFECTS_BUS, "Sfx plays on the bus Settings sets")
