class_name HelpBook
extends Control
## The help book: how the game is played, in a few pages (HelpPages) laid over the screen. It
## lies open at two leaves: the page's words on the left, and on the right a picture made
## from the table's own parts (its cards, the restraint, the gauges), in the colours of the
## man who has the table. A page whose picture is not made yet shows its words beside an
## empty leaf.
##
## Add one HelpBook to a screen, above everything else; it fills the screen and is hidden
## until `open(page, hyde, dials)`. While it is open the screen under it is shaded and takes
## no key, click or hover. Its foot holds its controls, drawn with MenuStyle: Back and Next,
## tags at the leaves' outer ends, turn the page, as the left and right keys do; Close, a
## plate over the fold, closes the book, as Esc, F1 or a click outside it do, and `closed` is
## sent.
##
## Run on its own (scenes/help_book.tscn) it shows one page, for a still; `--chosen=close`
## (or `back`, `next`) draws that control as under the pointer:
##
##   tools/shot.sh /abs/out.png res://scenes/help_book.tscn --page=3 --hyde
##
## With `--dials=<name>:<value>,...` (see ArenaBench) the page is of a run with those numbers.
##
## It works out no rule: every name and number comes from RulesConfig and the run's numbers.

## The book has been closed.
signal closed

## The open book, and each leaf's margins: at its outer edge and the spine, and at the top.
const SHEET := Vector2(1056.0, 552.0)
const SIDE := 40.0
const TOP := 34.0
## Where the picture lies, on the right leaf.
const PIC := Rect2(568.0, 40.0, 448.0, 452.0)
## The middle of the foot's line: the controls and the page's number sit on it.
const FOOT := SHEET.y - 38.0
## Between a tag and the words beside it.
const FOOT_GAP := 16.0
const TITLE_SIZE := 28
const WORD_SIZE := 19
const NOTE_SIZE := 16
## The room between two paragraphs.
const PARAGRAPH_GAP := 12.0
const SHADE := Color(Palette.NIGHT_1, 0.78)
const CLOSE_KEYS: Array[Key] = [KEY_ESCAPE, KEY_F1]
const BACK_KEYS: Array[Key] = [KEY_LEFT, KEY_PAGEUP]
const ON_KEYS: Array[Key] = [KEY_RIGHT, KEY_PAGEDOWN]
const LINE_MATERIAL: ShaderMaterial = preload("res://shaders/pencil_line_material.tres")
## How a card's picture that is a drawing is printed: its lines, in the colour it is drawn with.
const DRAWING_MATERIAL: ShaderMaterial = preload("res://shaders/card_drawing_material.tres")
## The size of the table's page whose zones the table's parts are laid out for (ArenaLayout).
const TABLE_PAGE := Vector2(1152.0, 648.0)
## Each man's colours: the leaves, their edge, and his light.
const TONES := {
	false: {"fill": Palette.PAGE_DARK, "edge": Palette.JEKYLL_DEEP, "light": Palette.JEKYLL},
	true: {"fill": Palette.INK_DEEP, "edge": Palette.HYDE_DEEP, "light": Palette.HYDE},
}

## What the pictures show beside the rules' own numbers: a table in the middle of a night.
## The gauges of the three symbols, {habit, craving, temper}.
const SAMPLE_GAUGES := {
	"lamp": [1, 2, 2],
	"heart": [0, 1, 0],
	"mirror": [2, 0, 1],
}
## The steps of restraint filled.
const SAMPLE_RESTRAINT := 3

var _page := 1
var _hyde := false
var _dials := RulesDials.new()
## The foot's controls: the way out, and the two that turn the page.
var _close := MenuPlate.new()
var _back := BookTag.new("help.back")
var _next := BookTag.new("help.next")

var _sheet := Control.new()
## The picture's parts, the pencil lines and drawings over them, and the writing over those.
var _picture := Control.new()
var _pencil := Control.new()
var _drawn := Control.new()
var _labels := Control.new()
## What the picture's layers draw, in the sheet's coordinates: {path, colour, width} or
## {sketch, box, colour} for the pencil; {picture, box, colour} for a picture that is a
## drawing; {text, at, size, colour, heavy, align, width} for the
## writing; {rect, colour} under the parts.
var _strokes: Array[Dictionary] = []
var _drawings: Array[Dictionary] = []
var _texts: Array[Dictionary] = []
var _rects: Array[Dictionary] = []
var _heavy := FontVariation.new()
var _light := FontVariation.new()


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_heavy.base_font = ThemeDB.fallback_font
	_heavy.variation_embolden = 0.9
	_heavy.spacing_glyph = 1
	_light.base_font = ThemeDB.fallback_font
	_light.variation_embolden = 0.35
	_sheet.size = SHEET
	_sheet.draw.connect(_draw_sheet)
	_pencil.material = LINE_MATERIAL
	_pencil.draw.connect(_draw_pencil)
	_drawn.material = DRAWING_MATERIAL
	_drawn.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_drawn.draw.connect(_draw_drawings)
	_labels.draw.connect(_draw_labels)
	add_child(_sheet)
	for layer: Control in [_sheet, _picture, _pencil, _drawn, _labels]:
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if layer != _sheet:
			layer.size = SHEET
			_sheet.add_child(layer)
	# The keys are the book's own (see `_input`), so the plate is never given them.
	_close.text = Text.say("help.close")
	_close.focus_mode = Control.FOCUS_NONE
	_close.pressed.connect(close)
	_close.size = _close.get_combined_minimum_size()
	_close.position = Vector2(SHEET.x * 0.5 - _close.size.x * 0.5, FOOT - MenuPlate.HEIGHT * 0.5).round()
	var tag_top := FOOT - CornerTags.HIT * 0.5
	# Each tag's word lines up with the leaf's words.
	_back.position = Vector2(SIDE - CornerTags.INSIDE, tag_top)
	_next.position = Vector2(SHEET.x - SIDE + CornerTags.INSIDE - _next.size.x, tag_top)
	for control: Control in [_close, _back, _next]:
		_sheet.add_child(control)


## A tag of the book's foot: a CornerTags tag that cannot be pressed past the first or the
## last page, its word then in CHALK_3 with no rule under it.
class BookTag:
	extends CornerTags.Tag

	var off := false:
		set(value):
			if value != off:
				off = value
				mouse_default_cursor_shape = Control.CURSOR_ARROW if off else Control.CURSOR_POINTING_HAND
				if off:
					held = false
				queue_redraw()

	func _init(key: String) -> void:
		super(key)

	func _draw() -> void:
		if not off:
			super()
			return
		var top := (CornerTags.HIT - CornerTags.HEIGHT) * 0.5
		draw_rect(Rect2(0.0, top, size.x, CornerTags.HEIGHT), MenuStyle.VEIL)
		MenuStyle.draw_label(self, Vector2(size.x * 0.5, top + CornerTags.HEIGHT * 0.5), words,
				MenuStyle.Style.TAG, Palette.CHALK_3)


func _ready() -> void:
	resized.connect(_lay_out)
	_lay_out()
	if get_tree().current_scene == self:
		# Run on its own: one page, for a still.
		open(int(Shot.arg("page")) if Shot.has_arg("page") else 1, Shot.has_arg("hyde"),
				RulesDials.make(ArenaBench.with_dials({})) if Shot.has_arg("dials") else null)
		if Shot.has_arg("words"):
			print_pages()
		match Shot.arg("chosen"):
			"close":
				_close.pin_state(MenuPlate.State.CHOSEN)
			"back":
				_back.lit = true
			"next":
				_next.lit = true
		Shot.run_if_requested(self)


## True while the book lies open.
func is_open() -> bool:
	return visible


## The number of the page it is open at, from 1.
func page() -> int:
	return _page


## Opens the book at page `number` (from 1), in Hyde's colours when `hyde` has the table, with
## the numbers the run plays by (the game's own when none are given).
func open(number: int = 1, hyde: bool = false, dials: RulesDials = null) -> void:
	_hyde = hyde
	_dials = dials if dials != null else RulesDials.new()
	_page = clampi(number, 1, HelpPages.count())
	_rest_controls()
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_lay_out()
	_show_page()
	Sfx.play("paper", 1.0, 0.8)


## Closes the book. Nothing when it is not open.
func close() -> void:
	if not visible:
		return
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rest_controls()
	_clear_picture()
	Sfx.play("paper", 0.85, 0.45)
	closed.emit()


## Turns `step` pages on (or back, below 0). Nothing past the first or the last page.
func turn(step: int) -> void:
	var to := clampi(_page + step, 1, HelpPages.count())
	if to == _page:
		return
	_page = to
	_back.off = _page <= 1
	_next.off = _page >= HelpPages.count()
	_show_page()
	Sfx.play("paper", 1.1, 0.6)


## Prints every page's words with how many they are: for a check of the pages' length.
func print_pages() -> void:
	for number in range(1, HelpPages.count() + 1):
		print("Page %d: %s (%d words)" % [number, HelpPages.title(number),
				HelpPages.word_count(number, _dials)])
		for paragraph in HelpPages.words(number, _dials):
			print("  ", paragraph)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	var key := event as InputEventKey
	var button := event as InputEventMouseButton
	if key:
		# A key let go is let through, so that what was held before the book is not left held.
		if not key.pressed:
			return
		get_viewport().set_input_as_handled()
		if key.keycode in BACK_KEYS:
			turn(-1)
		elif key.keycode in ON_KEYS:
			turn(1)
		elif key.keycode in CLOSE_KEYS and not key.echo:
			close()
	elif button:
		if button.button_index != MOUSE_BUTTON_LEFT:
			if button.pressed:
				get_viewport().set_input_as_handled()
			return
		var at := (_sheet.make_input_local(button) as InputEventMouseButton).position
		var tag := _tag_at(at)
		if not button.pressed:
			# A tag held down turns the page when it is let go over it; the plate's own release
			# is the plate's.
			var held := _back if _back.held else (_next if _next.held else null)
			if held == null:
				return
			get_viewport().set_input_as_handled()
			held.held = false
			if held == tag:
				turn(-1 if held == _back else 1)
			return
		# The plate takes its own press and release, as a control does.
		if _close.get_rect().has_point(at):
			return
		get_viewport().set_input_as_handled()
		if tag != null:
			tag.held = true
		elif not Rect2(Vector2.ZERO, SHEET).has_point(at):
			close()


# The tag of the foot under `point` of the sheet that can be pressed, or null.
func _tag_at(point: Vector2) -> BookTag:
	for tag: BookTag in [_back, _next]:
		if not tag.off and tag.get_rect().has_point(point):
			return tag
	return null


# The foot's controls at rest, none held or lit, and the tags that turn past the first or the
# last page off.
func _rest_controls() -> void:
	for tag: BookTag in [_back, _next]:
		tag.lit = false
		tag.held = false
	_back.off = _page <= 1
	_next.off = _page >= HelpPages.count()


func _lay_out() -> void:
	_sheet.position = ((size - SHEET) * 0.5).round()
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), SHADE)
	var shadow := StyleBoxFlat.new()
	shadow.bg_color = Color(Palette.OUTLINE, 0.0)
	shadow.shadow_color = Color(Palette.OUTLINE, 0.55)
	shadow.shadow_size = 14
	shadow.shadow_offset = Vector2(0.0, 5.0)
	shadow.set_corner_radius_all(4)
	draw_style_box(shadow, Rect2(_sheet.position, SHEET))


# ---------- the page ----------

func _stance() -> String:
	return "hyde" if _hyde else "jekyll"


func _light_colour() -> Color:
	return TONES[_hyde].light


# Lays the page's picture out anew and has every layer drawn again.
func _show_page() -> void:
	_clear_picture()
	match String(HelpPages.PAGES[_page - 1].picture):
		"board":
			_build_board()
		"round":
			_build_round()
		"men":
			_build_men()
		"hands":
			_build_hands()
		"gauges":
			_build_gauges()
	for layer: Control in [_sheet, _pencil, _drawn, _labels]:
		layer.queue_redraw()


func _clear_picture() -> void:
	for part in _picture.get_children():
		_picture.remove_child(part)
		part.queue_free()
	_strokes.clear()
	_drawings.clear()
	_texts.clear()
	_rects.clear()


# The two leaves, the left one's words, and what turns the page.
func _draw_sheet() -> void:
	var tone: Dictionary = TONES[_hyde]
	var rect := Rect2(Vector2.ZERO, SHEET)
	var paper := StyleBoxFlat.new()
	paper.bg_color = tone.fill
	paper.set_corner_radius_all(4)
	_sheet.draw_style_box(paper, rect)
	# The fold between the leaves: a shade that deepens towards it.
	var fold := SHEET.x * 0.5
	for i in 6:
		var reach := 26.0 - i * 4.0
		_sheet.draw_rect(Rect2(fold - reach, 2.0, reach * 2.0, SHEET.y - 4.0), Color(Palette.OUTLINE, 0.07))
	_sheet.draw_line(Vector2(fold, 2.0), Vector2(fold, SHEET.y - 2.0), Color(tone.edge, 0.8), 1.0)
	for mark: Dictionary in _rects:
		_sheet.draw_rect(mark.rect, mark.colour)
	var edge := StyleBoxFlat.new()
	edge.draw_center = false
	edge.border_color = tone.edge
	edge.set_border_width_all(2)
	edge.set_corner_radius_all(4)
	_sheet.draw_style_box(edge, rect)
	# The words.
	var width := fold - SIDE * 2.0
	var y := TOP
	_sheet.draw_string(_heavy, Vector2(SIDE, y + _heavy.get_ascent(TITLE_SIZE)), HelpPages.title(_page),
			HORIZONTAL_ALIGNMENT_LEFT, width, TITLE_SIZE, tone.light)
	y += TITLE_SIZE + 16.0
	_sheet.draw_line(Vector2(SIDE, y), Vector2(SIDE + width, y), Color(tone.light, 0.35), 1.0)
	y += 20.0
	for paragraph in HelpPages.words(_page, _dials):
		_sheet.draw_multiline_string(_light, Vector2(SIDE, y + _light.get_ascent(WORD_SIZE)), paragraph,
				HORIZONTAL_ALIGNMENT_LEFT, width, WORD_SIZE, -1, Palette.CHALK)
		y += _light.get_multiline_string_size(paragraph, HORIZONTAL_ALIGNMENT_LEFT, width, WORD_SIZE).y + PARAGRAPH_GAP
	# The foot: which page this is beside Back, and the keys beside Next.
	var foot := FOOT + _light.get_ascent(NOTE_SIZE) * 0.36
	var page_x := _back.position.x + _back.size.x + FOOT_GAP
	_sheet.draw_string(_light, Vector2(page_x, foot), Text.say("help.foot.page", {"page": _page, "pages": HelpPages.count()}),
			HORIZONTAL_ALIGNMENT_LEFT, -1, NOTE_SIZE, Palette.CHALK_2)
	# The keys keep clear of the plate's tails at their longest, set smaller if they must.
	var keys_end := _next.position.x - FOOT_GAP
	var keys_room := keys_end - (_close.position.x + _close.size.x + MenuPlate.OVERHANG.x + FOOT_GAP * 0.5)
	var keys := Text.say("help.foot.keys")
	var keys_px := NOTE_SIZE
	while keys_px > NOTE_SIZE - 3 and _light.get_string_size(keys, HORIZONTAL_ALIGNMENT_LEFT, -1, keys_px).x > keys_room:
		keys_px -= 1
	_sheet.draw_string(_light, Vector2(keys_end - keys_room, foot), keys,
			HORIZONTAL_ALIGNMENT_RIGHT, keys_room, keys_px, Palette.CHALK_3)


func _draw_pencil() -> void:
	for i in _strokes.size():
		var mark: Dictionary = _strokes[i]
		var pencil := Pencil.new(40 + i)
		pencil.colour = mark.colour
		if mark.has("sketch"):
			ArenaCardPictures.add(pencil, mark.sketch, mark.box, 1.6)
		else:
			pencil.stroke(mark.path, mark.width, 0.3)
		pencil.draw(_pencil)


func _draw_drawings() -> void:
	for mark: Dictionary in _drawings:
		var drawing := ArenaCardPictures.drawing(mark.picture)
		_drawn.draw_texture_rect(drawing, ArenaCardPictures.drawing_box(drawing, mark.box), false, mark.colour)


func _draw_labels() -> void:
	for mark: Dictionary in _texts:
		var font: Font = _heavy if mark.heavy else _light
		var px: int = mark.size
		var at: Vector2 = mark.at
		_labels.draw_multiline_string(font, at + Vector2(0.0, font.get_ascent(px)), mark.text, mark.align,
				mark.width, px, -1, mark.colour)


# ---------- what a picture is made of ----------

# Writing on the picture: its top left corner at `at`. With a `width` it is set in a column
# that wide from there, as `align` says, and wraps in it.
func _say(text: String, at: Vector2, px: int, colour: Color, heavy: bool = false,
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	_texts.append({"text": text, "at": at, "size": px, "colour": colour, "heavy": heavy, "align": align,
			"width": width})


# A card's picture fitted in `box`, in `colour`: drawn if it is a drawing, else in pencil.
func _card_picture(picture: String, box: Rect2, colour: Color) -> void:
	if ArenaCardPictures.drawing(picture):
		_drawings.append({"picture": picture, "box": box, "colour": colour})
	else:
		_strokes.append({"sketch": picture, "box": box, "colour": colour})


# A pencil line through `path`.
func _stroke(path: PackedVector2Array, colour: Color, width: float = 1.8) -> void:
	_strokes.append({"path": path, "colour": colour, "width": width})


# A pencil arrow from one point to another.
func _arrow(from: Vector2, to: Vector2, colour: Color) -> void:
	var way := (to - from).normalized()
	var side := Vector2(-way.y, way.x)
	_stroke(PackedVector2Array([from, to]), colour, 2.2)
	_stroke(PackedVector2Array([to - way * 11.0 + side * 7.0, to, to - way * 11.0 - side * 7.0]), colour, 2.2)


# A card of the table, its middle at `centre`.
func _card(data: Dictionary, centre: Vector2, zoom: float = 1.0, degrees: float = 0.0) -> void:
	var card := ArenaTravel.make_card(data)
	card.scale = Vector2(zoom, zoom)
	card.rotation_degrees = degrees
	card.position = centre - card.pivot_offset
	_picture.add_child(card)


# A part of the table that lays itself out in a zone of the table's page (ArenaLayout): that
# zone alone, `grow` wider all round, enlarged by `zoom`, its top left corner at `at`.
func _zoomed(part: Control, zone: Rect2, grow: Vector2, zoom: float, at: Vector2) -> void:
	var window := Control.new()
	window.clip_contents = true
	window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	window.position = at
	window.size = (zone.size + grow * 2.0) * zoom
	_picture.add_child(window)
	window.add_child(part)
	part.mouse_filter = Control.MOUSE_FILTER_IGNORE
	part.set_anchors_preset(Control.PRESET_TOP_LEFT)
	part.size = TABLE_PAGE
	part.scale = Vector2(zoom, zoom)
	part.position = (grow - zone.position) * zoom


# The gauges and the line as the table draws them, showing `gauges` ({symbol: [habit,
# craving, temper]}) and a line of `paper` Paper Roots against `ink` Ink Roots.
func _symbols(gauges: Dictionary, paper: int, ink: int) -> ArenaSymbols:
	var symbols := {}
	for sym: String in RulesConfig.ROOTS:
		var g: Array = gauges.get(sym, [0, 0, 0])
		symbols[sym] = {"habit": g[0], "craving": g[1], "temper": g[2], "paper": 0, "ink": 0,
				"paper_chips": _dials.root_chips, "ink_chips": _dials.root_chips}
	var part := ArenaSymbols.new()
	part.set_dials(_dials)
	part.show_table({"symbols": symbols, "line": {"paper": paper, "ink": ink}})
	return part


# ---------- the table, small ----------

## The deal the small table shows, and how much of its page the ink covers for each man.
const BOARD_SEED := 7
const BOARD_INK := {false: 18.0, true: 42.0}
## Where the small table lies in the picture, from the picture's top.
const BOARD_TOP := 96.0
const BOARD_LABEL := 18

# The table drawn small from its own parts (the page, its border, the round's numbers, the
# gauges and the line, the hand and the two controls), as it stands partway through a round,
# with its parts named on pencil lines.
func _build_board() -> void:
	var run := _board_run()
	var best := Rules.best(run)
	var table := RulesView.table(run, best.get("ids", []))
	var zoom := PIC.size.x / TABLE_PAGE.x
	var at := Vector2(PIC.position.x, PIC.position.y + BOARD_TOP)
	var page := Control.new()
	var paper := TextureRect.new()
	paper.material = load("res://shaders/arena_paper_material.tres")
	paper.texture = load("res://art/arena/paper_mask.png")
	paper.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	paper.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var border := ArenaBorder.new()
	border.material = LINE_MATERIAL
	border.rules = ArenaLayout.rules(TABLE_PAGE)
	var ink := ArenaInk.new()
	ink.paper = paper
	var numbers: ArenaNumbers = load("res://scenes/arena_numbers.tscn").instantiate()
	numbers.debug_keys = false
	var symbols: ArenaSymbols = load("res://scenes/arena_symbols.tscn").instantiate()
	var hand := ArenaHand.new()
	hand.enabled = false
	hand.covered = true
	var controls := ArenaControls.new()
	for part: Node in [paper, border, ink, numbers, symbols, hand, controls]:
		if part is Control:
			(part as Control).set_anchors_preset(Control.PRESET_FULL_RECT)
		page.add_child(part)
	page.size = TABLE_PAGE
	_zoomed(page, Rect2(Vector2.ZERO, TABLE_PAGE), Vector2.ZERO, zoom, at)
	ink.set_ink(BOARD_INK[_hyde], 40.0, not _hyde)
	ink.snap_to_stance()
	symbols.set_dials(run.dials)
	symbols.show_table(table)
	numbers.show_table(table)
	controls.hold_tallies(numbers)
	controls.show_table(table, best.get("ids", []).size())
	controls.rise(false)
	hand.show_table(table)
	hand.snap()
	_board_quiet(page)
	_board_labels(at, zoom)


# A run of the game's own rules partway through its first round: two cards played, one
# discard spent, the gauges as SAMPLE_GAUGES. As Hyde, the draught has been drunk.
func _board_run() -> RulesRun:
	var run := Rules.new_run({}, BOARD_SEED)
	run.dials = _dials
	if _hyde:
		Rules.drink(run)
	else:
		run.restraint = mini(SAMPLE_RESTRAINT, Rules.limit(run) - 1)
	for sym: String in SAMPLE_GAUGES:
		var g: Array = SAMPLE_GAUGES[sym]
		run.habit[sym] = g[0]
		run.craving[sym] = g[1]
		run.temper[sym] = g[2]
	run.plays = maxi(_dials.plays - 2, 1)
	run.discards = maxi(_dials.discards - 1, 0)
	run.score = int(Rules.target(run) * 0.4 / 10.0) * 10
	return run


# The small table takes no pointer: nothing on it lifts, lights or opens a note.
func _board_quiet(node: Node) -> void:
	if node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		_board_quiet(child)


# The five names, each with its pencil line to the part it names. A line is given in the
# table page's coordinates (ArenaLayout), from the name's end to the part.
func _board_labels(at: Vector2, zoom: float) -> void:
	var on := func(point: Vector2) -> Vector2: return at + point * zoom
	var top := PIC.position.y + 4.0
	var foot := at.y + TABLE_PAGE.y * zoom + 30.0
	var goal := ArenaLayout.goal(TABLE_PAGE)
	var line := ArenaLayout.balance(TABLE_PAGE)
	var restraint := ArenaLayout.restraint(TABLE_PAGE)
	var hand := ArenaLayout.hand(TABLE_PAGE)
	var play := ArenaLayout.controls_play(TABLE_PAGE)
	var discard := ArenaLayout.controls_discard(TABLE_PAGE)
	# [key, where the name's box lies, its width, how it is set, the line's points]
	var names := [
		["restraint", Vector2(PIC.position.x, top), 140.0, HORIZONTAL_ALIGNMENT_LEFT,
				[Vector2(PIC.position.x + 30.0, top + 26.0), on.call(Vector2(28.0, restraint.position.y + 30.0)),
				on.call(Vector2(restraint.position.x + 8.0, restraint.position.y + 30.0))]],
		["score", Vector2(PIC.position.x + 124.0, top), 200.0, HORIZONTAL_ALIGNMENT_CENTER,
				[Vector2(PIC.position.x + 224.0, top + 26.0), on.call(Vector2(goal.get_center().x, goal.position.y + 4.0))]],
		["dominance", Vector2(PIC.end.x - 140.0, top), 140.0, HORIZONTAL_ALIGNMENT_RIGHT,
				[Vector2(PIC.end.x - 60.0, top + 26.0), on.call(Vector2(line.end.x - 20.0, line.get_center().y))]],
		["hand", Vector2(PIC.position.x, foot), 160.0, HORIZONTAL_ALIGNMENT_LEFT,
				[Vector2(PIC.position.x + 40.0, foot - 4.0), on.call(Vector2(hand.position.x + 120.0, hand.end.y - 20.0))]],
		["tallies", Vector2(PIC.end.x - 260.0, foot), 260.0, HORIZONTAL_ALIGNMENT_RIGHT,
				[Vector2(PIC.end.x - 130.0, foot - 4.0), on.call(Vector2(discard.end.x - 16.0, discard.end.y - 6.0))]],
	]
	for name: Array in names:
		_say(Text.say("help.picture.board." + String(name[0])), name[1], BOARD_LABEL, Palette.CHALK, true, name[3], name[2])
		_stroke(PackedVector2Array(name[4]), _light_colour(), 1.6)
	# The plays left are PLAY's tally: the line to the discards' forks to it.
	var fork: Vector2 = names[4][4][0]
	_stroke(PackedVector2Array([fork, on.call(Vector2(play.end.x - 16.0, play.end.y - 6.0))]), _light_colour(), 1.6)


# ---------- the five pictures ----------

# A play: the man's best hand laid out with each card's Impact over it, the sum of what it
# scores and the first round's target, and under them PLAY and DISCARD as the table shows them.
func _build_round() -> void:
	var key := HelpPages.best_hand(_stance())
	var hand: Dictionary = RulesConfig.HANDS[_stance()][key]
	var cards := HelpPages.cards_of(_stance(), key, _dials)
	var mid := PIC.position.x + PIC.size.x * 0.5
	var top := PIC.position.y + 2.0
	var chips := int(hand.chips)
	var sum := str(chips)
	for i in cards.size():
		var place := i - (cards.size() - 1) * 0.5
		var x := mid + place * 122.0
		_say(Text.say("help.picture.round.impact", {"chips": cards[i].chips}), Vector2(x - 61.0, top), NOTE_SIZE,
				_light_colour(), true, HORIZONTAL_ALIGNMENT_CENTER, 122.0)
		_card(cards[i], Vector2(x, top + 106.0 + absf(place) * 6.0), 1.1, place * 4.0)
		chips += int(cards[i].chips)
		sum += " + %d" % cards[i].chips
	var y := top + 202.0
	var column := Vector2(PIC.position.x, 0.0)
	_say(RulesConfig.hand_name(key), column + Vector2(0.0, y), 24, _light_colour(), true, HORIZONTAL_ALIGNMENT_CENTER, PIC.size.x)
	_say(Text.say("help.picture.round.sum", {"sum": sum, "chips": chips}), column + Vector2(0.0, y + 38.0), WORD_SIZE, Palette.CHALK, false,
			HORIZONTAL_ALIGNMENT_CENTER, PIC.size.x)
	_say(Text.say("help.picture.round.score", {"chips": chips, "mult": hand.mult,
			"score": ArenaMomentRound.thousands(chips * int(hand.mult))}),
			column + Vector2(0.0, y + 66.0), WORD_SIZE, Palette.CHALK, true, HORIZONTAL_ALIGNMENT_CENTER, PIC.size.x)
	_say(Text.say("help.picture.round.target",
			{"target": ArenaMomentRound.thousands(int(RulesConfig.targets(_dials, 0)[0]))}),
			column + Vector2(0.0, y + 104.0), NOTE_SIZE, Palette.CHALK_2, false, HORIZONTAL_ALIGNMENT_CENTER, PIC.size.x)
	_round_controls(y + 146.0, cards.size())


# PLAY and DISCARD as the table draws them with `chosen` cards chosen, the play ready and the
# run's plays and discards in their tallies, their top `y` on the sheet. They are drawn only:
# nothing in them takes the pointer.
func _round_controls(y: float, chosen: int) -> void:
	var zone := ArenaLayout.controls_play(TABLE_PAGE).merge(ArenaLayout.controls_discard(TABLE_PAGE))
	# Room round them for the ready one's glow.
	var grow := Vector2(12.0, 12.0)
	var controls := ArenaControls.new()
	_zoomed(controls, zone, grow, 1.0, Vector2(PIC.position.x + (PIC.size.x - zone.size.x) * 0.5 - grow.x, y - grow.y))
	# The tallies are the numbers' own, laid over the buttons; the rest of the numbers is not shown.
	var numbers := ArenaNumbers.new()
	numbers.visible = false
	numbers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	controls.get_parent().add_child(numbers)
	numbers.size = TABLE_PAGE
	controls.hold_tallies(numbers)
	controls.show_table({"phase": "play", "stance": _stance(), "play": {"ok": true}, "can_pass": {"ok": false},
			"plays": _dials.plays, "discards": _dials.discards}, chosen)
	numbers.set_plays(_dials.plays).custom_step(1.0)
	numbers.set_discards(_dials.discards).custom_step(1.0)
	for part: Node in controls.get_children():
		if part is Control:
			(part as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE


# Two men: a Paper Root and its Ink twin, what hands the table from one man to the other, and
# under them the restraint part filled and the Dominance bar, each named.
func _build_men() -> void:
	var sym: String = RulesConfig.ROOTS[0]
	var left := PIC.position.x + 84.0
	var right := PIC.end.x - 84.0
	var top := PIC.position.y + 30.0
	var men := [[Text.say("help.picture.men.jekyll"), Text.say("help.picture.men.jekyll_roots"), left, false],
			[Text.say("help.picture.men.hyde"), Text.say("help.picture.men.hyde_roots"), right, true]]
	for man: Array in men:
		var x: float = man[2]
		_card(HelpPages.root(sym, man[3], _dials), Vector2(x, top + 70.0))
		_say(man[0], Vector2(x - 84.0, top + 150.0), 20, TONES[man[3]].light, true, HORIZONTAL_ALIGNMENT_CENTER, 168.0)
		_say(man[1], Vector2(x - 84.0, top + 178.0), NOTE_SIZE, Palette.CHALK, false, HORIZONTAL_ALIGNMENT_CENTER, 168.0)
	# Between them, who the table goes to: the draught one way, salt the other.
	var from := left + 66.0
	var to := right - 66.0
	_say(Text.say("help.picture.men.draught"), Vector2(from, top + 22.0), NOTE_SIZE, Palette.HYDE, false, HORIZONTAL_ALIGNMENT_CENTER, to - from)
	_arrow(Vector2(from + 6.0, top + 54.0), Vector2(to - 6.0, top + 54.0), Palette.HYDE)
	_arrow(Vector2(to - 6.0, top + 92.0), Vector2(from + 6.0, top + 92.0), Palette.SALT)
	_say(Text.say("help.picture.men.salt"), Vector2(from, top + 100.0), NOTE_SIZE, Palette.SALT, false, HORIZONTAL_ALIGNMENT_CENTER, to - from)
	# The restraint, as the table shows it.
	var zoom := 1.4
	var zone := ArenaLayout.restraint(TABLE_PAGE)
	var restraint := ArenaRestraint.new()
	restraint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	restraint.limit = _dials.restraint_limit
	restraint.meter = mini(SAMPLE_RESTRAINT, restraint.limit - 1)
	restraint.size = zone.size
	restraint.scale = Vector2(zoom, zoom)
	# Its steps are what is centred: the first lies a step's width in from its left edge.
	var steps := ArenaRestraint.PITCH * (restraint.limit + 1) * zoom
	restraint.position = Vector2(PIC.position.x + (PIC.size.x - steps) * 0.5, top + 216.0)
	_picture.add_child(restraint)
	restraint.snap()
	_build_men_dominance(top + 340.0)


# Page 4's Dominance bar as the table draws it, named over it, its name's top at `y`.
func _build_men_dominance(y: float) -> void:
	# What it shows: the starting deck's Virtues against the Vices that join it first.
	var paper := 0
	for key: String in RulesConfig.STARTING_DECK:
		if RulesConfig.ROOT.has(key):
			paper += 1
	var ink := RulesConfig.FIRST_ARRIVAL.size()
	_say(Text.say("help.picture.men.dominance"), Vector2(PIC.position.x, y), 18, Palette.CHALK, true,
			HORIZONTAL_ALIGNMENT_CENTER, PIC.size.x)
	var zone := ArenaLayout.balance(TABLE_PAGE)
	var grow := Vector2(4.0, 4.0)
	var at := Vector2(PIC.position.x + (PIC.size.x - zone.size.x - grow.x * 2.0) * 0.5, y + 30.0)
	_zoomed(_symbols({}, paper, ink), zone, grow, 1.0, at)


# The cards and the table of hands. At the table's head corner, small, the kinds of card: a
# Virtue, its Vice and a Factor. Under them, each pattern of Virtues and Vices, and the hand
# each man makes of it with its Impact and Scale. The column of the man at the table is lit.
func _build_hands() -> void:
	var x := PIC.position.x
	var top := PIC.position.y
	# Jekyll's column begins far enough right that the cards and the widest row label keep
	# clear of it, lit or not; the two columns share what is left of the picture's width.
	var label_w := _hands_kinds(top)
	for row: Dictionary in RulesConfig.ROWS:
		label_w = maxf(label_w, _light.get_string_size(RulesConfig.row_label(row.key), HORIZONTAL_ALIGNMENT_LEFT, -1.0, NOTE_SIZE).x)
	var lit_pad := 8.0
	var gap := 10.0
	var left := ceilf(label_w) + gap + lit_pad
	var column_w := floorf((PIC.size.x - left) / 2.0)
	var columns := {"jekyll": x + left, "hyde": x + left + column_w}
	# A hand's name wraps in its column. Each name ends just above its numbers, and the numbers
	# of a row are level.
	var name_w := column_w - 10.0
	var line_step := 18.0
	var pitch := 62.0
	var head := ArenaCard.SIZE.y * HANDS_CARD_ZOOM + 4.0
	_rects.append({"rect": Rect2(columns[_stance()] - lit_pad, top - 4.0, column_w, head + 4.0 + pitch * RulesConfig.ROWS.size()),
			"colour": Color(_light_colour(), 0.09)})
	_say(Text.say("help.picture.hands.jekyll"), Vector2(columns.jekyll, top + head - 28.0), 18, Palette.JEKYLL, true)
	_say(Text.say("help.picture.hands.hyde"), Vector2(columns.hyde, top + head - 28.0), 18, Palette.HYDE, true)
	var y := top + head + 4.0
	for row: Dictionary in RulesConfig.ROWS:
		_rects.append({"rect": Rect2(x, y - 3.0, PIC.size.x, 1.0), "colour": Color(Palette.RULE, 0.8)})
		var marks: Array = HelpPages.PATTERNS[row.key]
		for i in marks.size():
			var mark: String = marks[i]
			var ink := mark.ends_with("*")
			_card_picture(ArenaCardPictures.picture_of(mark.trim_suffix("*"), ink),
					Rect2(x + i * 28.0, y + 3.0, 25.0, 25.0), Palette.HYDE if ink else Palette.CHALK)
		_say(RulesConfig.row_label(row.key), Vector2(x, y + 36.0), NOTE_SIZE, Palette.CHALK)
		var numbers_y := y + 39.0
		for stance: String in columns:
			if String(row[stance]) == "":
				_say(Text.say("help.picture.hands.none"), Vector2(columns[stance], numbers_y), NOTE_SIZE, Palette.CHALK_3)
				continue
			var hand: Dictionary = RulesConfig.HANDS[stance][row[stance]]
			var shown := _wrap(RulesConfig.hand_name(row[stance]), NOTE_SIZE, name_w)
			for i in shown.size():
				_say(shown[i], Vector2(columns[stance], numbers_y - 3.0 - (shown.size() - i) * line_step), NOTE_SIZE,
						Palette.JEKYLL if stance == "jekyll" else Palette.HYDE, true)
			_say(Text.say("help.picture.hands.numbers", {"chips": hand.chips, "mult": hand.mult}), Vector2(columns[stance], numbers_y), NOTE_SIZE,
					Palette.CHALK)
		y += pitch
	_say(Text.say("help.picture.hands.foot"), Vector2(x, y), NOTE_SIZE, Palette.CHALK_2)


## How much smaller than on the table the cards at the head of the table of hands are.
const HANDS_CARD_ZOOM := 0.46


# The kinds of card, small, in a row from the picture's top left at `top`: the first symbol's
# Virtue, its Vice and the first Factor, in the colours of the man at the table. Gives how wide
# the row is.
func _hands_kinds(top: float) -> float:
	var sym: String = RulesConfig.ROOTS[0]
	var kind: String = RulesConfig.FACTORS[0]
	var factor := {"id": 2, "t": "factor", "key": kind, "ink": _hyde, "name": RulesConfig.factor_name(kind, _stance()),
			"chips": _dials.factor_chips, "base": _dials.factor_chips, "text": RulesConfig.factor_text(kind, _stance(), _dials)}
	var cards := [HelpPages.root(sym, false, _dials, 0), HelpPages.root(sym, true, _dials, 1), factor]
	var card := ArenaCard.SIZE * HANDS_CARD_ZOOM
	var pitch := card.x + 6.0
	for i in cards.size():
		_card(cards[i], Vector2(PIC.position.x + card.x * 0.5 + i * pitch, top + card.y * 0.5), HANDS_CARD_ZOOM)
	return pitch * (cards.size() - 1) + card.x


# `text` broken into lines no wider than `width` in the heavy font at `px`, at its spaces.
func _wrap(text: String, px: int, width: float) -> PackedStringArray:
	var out := PackedStringArray()
	var line := ""
	for word: String in text.split(" "):
		var longer := word if line == "" else line + " " + word
		if line != "" and _heavy.get_string_size(longer, HORIZONTAL_ALIGNMENT_LEFT, -1.0, px).x > width:
			out.append(line)
			line = word
		else:
			line = longer
	out.append(line)
	return out


# The gauges as the table draws them, with each of a gauge's three counts named, and under
# them a Vice and a Virtue of the first symbol, with what its gauge adds to each.
func _build_gauges() -> void:
	var zoom := 1.4
	var grow := Vector2(8.0, 8.0)
	var zone := ArenaLayout.symbols(TABLE_PAGE)
	var at := PIC.position + Vector2(0.0, 84.0)
	var part := _symbols(SAMPLE_GAUGES, 0, 0)
	_zoomed(part, zone, grow, zoom, at)
	# Over the first gauge, the names of its counts, each joined to its marks.
	var first: String = RulesConfig.ROOTS[0]
	var to_sheet := _sheet.get_global_transform().affine_inverse()
	var habit := to_sheet * part.pay_place(first, "habit")
	var temper := to_sheet * part.pay_place(first, "temper")
	# The pips lie between the symbol's sketch and the bar before Temper.
	var craving := Vector2(temper.x - 37.0 * zoom, temper.y)
	var gauge_top := at.y + grow.y * zoom - 2.0
	var names := [[Text.say("help.picture.gauges.habit"), habit.x, 44.0, ArenaSymbols.HABIT],
			[Text.say("help.picture.gauges.craving"), craving.x, 78.0, ArenaSymbols.INK],
			[Text.say("help.picture.gauges.temper"), temper.x, 44.0, ArenaSymbols.TEMPER]]
	for count: Array in names:
		var x: float = count[1]
		var label_top: float = gauge_top - float(count[2])
		_say(count[0], Vector2(x - 60.0, label_top), 18, count[3], true, HORIZONTAL_ALIGNMENT_CENTER, 120.0)
		_stroke(PackedVector2Array([Vector2(x, label_top + 26.0), Vector2(x, gauge_top)]), count[3], 1.6)
	# Beside each gauge, its symbol's name.
	var names_x := at.x + (grow.x + 172.0) * zoom
	for i in RulesConfig.ROOTS.size():
		var middle := at.y + (grow.y + ArenaSymbols.GAUGE_H * 0.5 + i * ArenaSymbols.GAUGE_STEP) * zoom
		_say(RulesConfig.root_label(RulesConfig.ROOTS[i]), Vector2(names_x, middle - 12.0), 18, Palette.CHALK, true)
	var foot_y := at.y + (zone.size.y + grow.y * 2.0) * zoom + 10.0
	_say(Text.say("help.picture.gauges.foot"), Vector2(PIC.position.x, foot_y), NOTE_SIZE, Palette.CHALK_2,
			false, HORIZONTAL_ALIGNMENT_LEFT, PIC.size.x)
	# The first symbol's Vice and Virtue, as a hand shows them with these gauges.
	var cards_y := foot_y + 54.0
	for i in 2:
		_build_gauges_card(first, i == 0, Vector2(PIC.position.x + i * PIC.size.x * 0.5, cards_y))


# One Root of `sym` with page 5's gauges at `corner` (the top left of its half of the picture):
# the card as a hand shows it, and beside it its name and the Impact and Scale its gauge adds
# when it is played alone, as the rules score that play.
func _build_gauges_card(sym: String, ink: bool, corner: Vector2) -> void:
	var run := RulesRun.new()
	run.dials = _dials
	run.stance = "hyde" if ink else "jekyll"
	for s: String in SAMPLE_GAUGES:
		run.habit[s] = SAMPLE_GAUGES[s][0]
		run.craving[s] = SAMPLE_GAUGES[s][1]
		run.temper[s] = SAMPLE_GAUGES[s][2]
	var card := RulesCard.make(0, sym, ink)
	var entry := RulesView.entry(run, card, run.stance)
	var chips := 0
	var mult := 0
	for step: Dictionary in RulesHands.evaluate(run, [card]).get("steps", []):
		if int(step.id) != card.id:
			continue
		if step.kind == "root":
			chips += int(step.chips) - int(entry.base)
		elif step.kind == "gauge":
			mult += int(step.mult)
	var zoom := 0.8
	_card(entry, corner + Vector2(44.0, 60.0), zoom)
	var x := corner.x + 92.0
	var width := PIC.size.x * 0.5 - 96.0
	_say(entry.name, Vector2(x, corner.y + 14.0), 18, TONES[ink].light, true, HORIZONTAL_ALIGNMENT_LEFT, width)
	_say(Text.say("help.picture.gauges.impact", {"chips": chips}), Vector2(x, corner.y + 46.0), NOTE_SIZE, Palette.CHALK,
			false, HORIZONTAL_ALIGNMENT_LEFT, width)
	_say(Text.say("help.picture.gauges.scale", {"mult": mult}), Vector2(x, corner.y + 70.0), NOTE_SIZE, Palette.CHALK,
			false, HORIZONTAL_ALIGNMENT_LEFT, width)
