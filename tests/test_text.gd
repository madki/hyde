extends "res://tests/case.gd"
## The string tables under text/ and the scripts that read them: each file is well formed, every
## key a script asks for is there, every row is asked for, no words the player reads are left in
## the scripts, and the story's table agrees with StoryLines. Lengths are not checked here:
## tools/text.sh reports them.

const FILES := ["story", "teach", "notices", "hover", "help", "rules", "screens", "common"]
const HEADER := ["key", "en", "_when", "_limit"]
const STORY_HEADER := ["key", "en", "_when", "_limit", "_hand", "_from"]
## Where the scripts are that read the tables.
const READERS := ["res://scripts", "res://sim"]
## Scripts whose strings only a developer sees.
const STAYS := ["res://scripts/perf.gd", "res://scripts/shot.gd", "res://scripts/arena_cards.gd"]
## Calls whose strings only a developer sees.
const DEVELOPER_CALLS := ["push_error(", "print(", "Shot."]
## Scripts whose words are not yet moved into the tables. Each group is taken out as its words
## move, until the list is empty.
const NOT_YET := [
	# The first night's notes.
	"res://scripts/arena_firsts.gd",
	# Notices and captions in play.
	"res://scripts/arena_beats.gd",
	"res://scripts/arena_captions.gd",
	"res://scripts/arena_card_moments.gd",
	"res://scripts/arena_controls.gd",
	"res://scripts/arena_moment_after.gd",
	"res://scripts/arena_moment_breakout.gd",
	"res://scripts/arena_moment_cards.gd",
	"res://scripts/arena_moment_discard.gd",
	"res://scripts/arena_moment_drink.gd",
	"res://scripts/arena_moment_end.gd",
	"res://scripts/arena_moment_pass.gd",
	"res://scripts/arena_moment_play.gd",
	"res://scripts/arena_moment_rescue.gd",
	"res://scripts/arena_moment_round.gd",
	"res://scripts/arena_moment_salt.gd",
	"res://scripts/arena_moment_shift.gd",
	"res://scripts/arena_notice.gd",
	"res://scripts/arena_pace.gd",
	"res://scripts/arena_pop.gd",
	"res://scripts/arena_reward.gd",
	# Hover notes, the Shift sheet and tooltips.
	"res://scripts/arena_card.gd",
	"res://scripts/arena_card_note.gd",
	"res://scripts/arena_danger.gd",
	"res://scripts/arena_extra_ghosts.gd",
	"res://scripts/arena_extra_previews.gd",
	"res://scripts/arena_extra_sound.gd",
	"res://scripts/arena_extra_twist.gd",
	"res://scripts/arena_extra_views.gd",
	"res://scripts/arena_hand.gd",
	"res://scripts/arena_heading.gd",
	"res://scripts/arena_means.gd",
	"res://scripts/arena_numbers.gd",
	"res://scripts/arena_pile.gd",
	"res://scripts/arena_pile_view.gd",
	"res://scripts/arena_piles.gd",
	"res://scripts/arena_restraint.gd",
	"res://scripts/arena_road.gd",
	"res://scripts/arena_shown.gd",
	"res://scripts/arena_symbols.gd",
	"res://scripts/arena_table.gd",
	"res://scripts/arena_tabs.gd",
	"res://scripts/arena_travel.gd",
	"res://scripts/arena_twist.gd",
	"res://scripts/arena_views.gd",
	"res://scripts/arena_zones.gd",
	# The help book.
	"res://scripts/help_book.gd",
	"res://scripts/help_pages.gd",
	# The rules' words.
	"res://scripts/rules/rules.gd",
	"res://scripts/rules/rules_card.gd",
	"res://scripts/rules/rules_config.gd",
	"res://scripts/rules/rules_dials.gd",
	"res://scripts/rules/rules_hands.gd",
	"res://scripts/rules/rules_rng.gd",
	"res://scripts/rules/rules_run.gd",
	"res://scripts/rules/rules_view.gd",
	# The screens, and every other script.
	"res://scripts/alley.gd",
	"res://scripts/alley_background.gd",
	"res://scripts/arena.gd",
	"res://scripts/arena_border.gd",
	"res://scripts/arena_burst.gd",
	"res://scripts/arena_card_pictures.gd",
	"res://scripts/arena_crack.gd",
	"res://scripts/arena_ghost_marks.gd",
	"res://scripts/arena_ink.gd",
	"res://scripts/arena_layout.gd",
	"res://scripts/arena_numbers_preview.gd",
	"res://scripts/arena_pour.gd",
	"res://scripts/arena_shake.gd",
	"res://scripts/arena_stage.gd",
	"res://scripts/ending.gd",
	"res://scripts/lab.gd",
	"res://scripts/lab_background.gd",
	"res://scripts/music.gd",
	"res://scripts/palette.gd",
	"res://scripts/pencil.gd",
	"res://scripts/place_panel.gd",
	"res://scripts/run_save.gd",
	"res://scripts/scene_flow.gd",
	"res://scripts/settings.gd",
	"res://scripts/settings_cog.gd",
	"res://scripts/settings_sheet.gd",
	"res://scripts/sfx.gd",
	"res://scripts/shop_deck_strip.gd",
	"res://scripts/shop_deck_view.gd",
	"res://scripts/shop_keys.gd",
	"res://scripts/shop_sheet.gd",
	"res://scripts/shop_ware.gd",
	"res://scripts/split_transition.gd",
	"res://scripts/title.gd",
	"res://scripts/title_arrange.gd",
	"res://scripts/title_background.gd",
	"res://scripts/wordmark.gd",
]


func test_each_file_is_well_formed() -> void:
	var seen := {}
	for name: String in FILES:
		var path := "res://text/%s.csv" % name
		var bytes := FileAccess.get_file_as_bytes(path)
		ok(not bytes.is_empty(), "%s exists" % path)
		ok(bytes.size() < 3 or not (bytes[0] == 0xEF and bytes[1] == 0xBB and bytes[2] == 0xBF), "%s: no byte order mark" % path)
		ok(not bytes.has(13), "%s: LF line endings only" % path)
		var rows := _rows(name)
		eq(Array(rows.header), STORY_HEADER if name == "story" else HEADER, "%s: the header" % path)
		for row: Dictionary in rows.rows:
			ok(row.key != "" and row.en != "", "%s: a row with a key and words (%s)" % [path, row.key])
			ok(row.key.begins_with(name + "."), "%s: %s begins with the file's name" % [path, row.key])
			ok(not seen.has(row.key), "%s: %s is in one file only (also %s)" % [path, row.key, seen.get(row.key, "")])
			seen[row.key] = name


func test_every_key_asked_for_is_there() -> void:
	var keys := _all_keys()
	for path: String in _scripts(READERS + ["res://tests"]):
		for said: String in _said(path):
			if not said.ends_with("."):
				ok(keys.has(said), "%s asks for %s, which is in no table" % [path, said])
			else:
				var any := false
				for key: String in keys:
					if key.begins_with(said):
						any = true
						break
				ok(any, "%s asks for keys beginning %s, and there are none" % [path, said])


func test_every_row_is_asked_for() -> void:
	var literals := {}
	var prefixes := []
	for path: String in _scripts(READERS):
		for s: String in _code_strings(path):
			literals[s] = true
		for said: String in _said(path):
			if said.ends_with("."):
				prefixes.append(said)
	for key: String in _all_keys():
		var used := literals.has(key)
		for prefix: String in prefixes:
			used = used or key.begins_with(prefix)
		ok(used, "%s is asked for by no script" % key)


func test_no_words_left_in_the_scripts() -> void:
	# The chapters the story's lines are cut from are notes for the editor, kept beside them.
	var chapters := {}
	for row: Dictionary in _rows("story").rows:
		chapters[row._from] = true
	var upper := RegEx.create_from_string("[A-Z]")
	for path: String in _scripts(["res://scripts"]):
		if path in STAYS or path in NOT_YET or path.ends_with("_bench.gd"):
			continue
		for line: String in FileAccess.get_file_as_string(path).split("\n"):
			var developer := false
			for call: String in DEVELOPER_CALLS:
				developer = developer or line.contains(call)
			if developer:
				continue
			for s: String in _strings(line):
				if s.contains(" ") and upper.search(s) != null and not chapters.has(s):
					ok(false, "%s: words left in the script: %s" % [path, s])


func test_story_agrees_with_story_lines() -> void:
	var entries := {}
	for key: String in StoryLines.LINES:
		entries[StoryLines.LINES[key].key] = StoryLines.LINES[key]
	for id: String in StoryLines.LETTERS:
		for part: Dictionary in StoryLines.LETTERS[id]:
			entries[part.key] = part
	var rows := {}
	for row: Dictionary in _rows("story").rows:
		rows[row.key] = row
		if row._hand == "" and row._from == "":
			continue
		ok(entries.has(row.key), "%s is a line or a letter's part of StoryLines" % row.key)
		var entry: Dictionary = entries.get(row.key, {})
		eq([row._hand, row._from], [entry.get("hand"), entry.get("from")], "%s: hand and chapter" % row.key)
	for key: String in entries:
		ok(rows.has(key), "%s has a row in story.csv" % key)
	for id: String in ArenaMomentEnd.ENDINGS:
		ok(rows.has(ArenaMomentEnd.ENDINGS[id]), "the name of the ending %s has a row" % id)


func test_the_helper() -> void:
	eq(Text.number(0), "no", "nought is no")
	eq(Text.number(8), "eight", "eight in words")
	eq(Text.number(9), "9", "nine in digits")
	eq(Text.list([]), "", "an empty list")
	eq(Text.list(["a"]), "a", "a list of one")
	eq(Text.list(["a", "b"]), "a and b", "a list of two")
	eq(Text.list(["a", "b", "c"]), "a, b and c", "a list of three")
	eq(Text.say("story.breakout"), "My devil had been long caged, he came out roaring.", "a line read by its key")


# The header and rows of one table, each row a Dictionary by the header's names.
func _rows(name: String) -> Dictionary:
	var f := FileAccess.open("res://text/%s.csv" % name, FileAccess.READ)
	if f == null:
		return {"header": PackedStringArray(), "rows": []}
	var header := f.get_csv_line()
	var rows := []
	while not f.eof_reached():
		var cells := f.get_csv_line()
		if cells.size() == 1 and cells[0] == "":
			continue
		var row := {}
		for i in header.size():
			row[header[i]] = cells[i] if i < cells.size() else ""
		rows.append(row)
	return {"header": header, "rows": rows}


func _all_keys() -> Dictionary:
	var keys := {}
	for name: String in FILES:
		for row: Dictionary in _rows(name).rows:
			keys[row.key] = true
	return keys


# Every .gd file under the folders.
func _scripts(folders: Array) -> Array:
	var out := []
	for folder: String in folders:
		var dir := DirAccess.open(folder)
		if dir == null:
			continue
		for f in dir.get_files():
			if f.ends_with(".gd"):
				out.append(folder.path_join(f))
		for sub in dir.get_directories():
			out.append_array(_scripts([folder.path_join(sub)]))
	return out


# The literal keys and prefixes a script passes to Text.say.
func _said(path: String) -> Array:
	var out := []
	var call := RegEx.create_from_string("Text\\.say\\(\\s*\"([^\"\\\\]*)\"")
	for line: String in FileAccess.get_file_as_string(path).split("\n"):
		for m in call.search_all(_code(line)):
			out.append(m.get_string(1))
	return out


# Every string in a script's code.
func _code_strings(path: String) -> Array:
	var out := []
	for line: String in FileAccess.get_file_as_string(path).split("\n"):
		out.append_array(_strings(line))
	return out


# A line without its comment.
func _code(line: String) -> String:
	var quote := ""
	var i := 0
	while i < line.length():
		var c := line[i]
		if quote != "":
			if c == "\\":
				i += 1
			elif c == quote:
				quote = ""
		elif c == "\"" or c == "'":
			quote = c
		elif c == "#":
			return line.substr(0, i)
		i += 1
	return line


# The string literals in a line's code, unescaped.
func _strings(line: String) -> Array:
	var out := []
	var code := _code(line)
	var quote := ""
	var start := 0
	var i := 0
	while i < code.length():
		var c := code[i]
		if quote != "":
			if c == "\\":
				i += 1
			elif c == quote:
				out.append(code.substr(start, i - start).c_unescape())
				quote = ""
		elif c == "\"" or c == "'":
			quote = c
			start = i + 1
		i += 1
	return out
