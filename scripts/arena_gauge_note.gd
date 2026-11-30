class_name ArenaGaugeNote
extends PanelContainer
## The note one part of a gauge opens when the pointer rests on it, on the paper of the story's
## page (StoryPage.paper), as a card's note is. Temper and Habit show what that symbol's Paper
## or Ink Root scores now (ArenaScoreNote), and in chalk how the gauge is earned. The meter
## (the drawing, the pips and the bar) shows its pips as full as Craving is, what each pip adds,
## and where the pips go: to one Habit tally at the cap, to Temper by Tame the Other; and in
## chalk how Craving rises.
##
## `show_part` fills it from the symbol's gauges and the run's dials; it works out no rule.

## The words are broken into lines no wider than this, in pixels.
const WIDTH := 330.0

var _rows := VBoxContainer.new()
var _score := ArenaScoreNote.new()
var _meter := _Meter.new()
var _per_pip := Label.new()
var _words := Label.new()
var _chalk := FontVariation.new()


func _init() -> void:
	_chalk.base_font = ThemeDB.fallback_font
	_chalk.variation_embolden = 0.5
	var box := StoryPage.paper()
	box.set_content_margin_all(12)
	add_theme_stylebox_override("panel", box)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows.add_theme_constant_override("separation", 8)
	ArenaPop.dress(_per_pip, ArenaSymbols.INK, ArenaPop.WORDS_SIZE)
	_per_pip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_words.add_theme_font_override("font", _chalk)
	_words.add_theme_font_size_override("font_size", ArenaViews.NOTE_SIZE)
	_words.add_theme_color_override("font_color", Palette.CHALK)
	for part: Control in [_score, _meter, _per_pip, _words]:
		_rows.add_child(part)
	add_child(_rows)


## Fills the note for one part of the gauge of `sym`: "temper", "habit" or "craving" (the
## meter). `gauges` is the symbol's row of RulesView.table().symbols, `d` the run's dials.
func show_part(sym: String, part: String, gauges: Dictionary, d: RulesDials) -> void:
	var paper := RulesConfig.root_paper(sym)
	var ink := RulesConfig.root_ink(sym)
	var meter := part == "craving"
	_score.visible = not meter
	_meter.visible = meter
	_per_pip.visible = meter
	var said := ""
	if meter:
		_meter.show_craving(int(gauges.craving), d.craving_cap - 1, d.craving_cap,
				RulesConfig.hand_name("sublimation"))
		_per_pip.text = Text.say("hover.gauge_note.per_pip", {"chips": d.craving_chips, "ink": ink})
		said = Text.say("hover.gauge_note.rise", {"ink": ink, "rise": RulesConfig.hand_name("stirring")})
	else:
		var ink_side := part == "habit"
		_score.show_root(sym, ink_side, gauges, d)
		if ink_side:
			said = Text.say("hover.gauge_note.habit", {"cap": d.craving_cap, "ink": ink})
		else:
			said = Text.say("hover.gauge_note.temper",
					{"turn": RulesConfig.hand_name("sublimation"), "paper": paper, "ink": ink})
	_words.text = "\n".join(_wrap(_chalk, said, ArenaViews.NOTE_SIZE, WIDTH))
	size = Vector2.ZERO
	reset_size()


## Words broken into lines no wider than `width`, at word ends.
static func _wrap(font: Font, text: String, px: int, width: float) -> PackedStringArray:
	var out := PackedStringArray()
	var line := ""
	for word in text.split(" ", false):
		var next := word if line == "" else line + " " + word
		if line != "" and font.get_string_size(next, HORIZONTAL_ALIGNMENT_LEFT, -1.0, px).x > width:
			out.append(line)
			line = word
		else:
			line = next
	if line != "":
		out.append(line)
	return out


## The meter's picture, drawn as the gauge draws it: one Habit tally, an arrow from the pips
## to it marked with the cap, the pips filled to Craving, an arrow from them to Temper's
## tallies marked with Tame the Other's name, and those tallies, one for each pip.
class _Meter extends Control:
	const ARROW := 96.0
	const LABEL_SIZE := 12
	const GAP := 8.0

	var _lines := Control.new()
	var _craving := 0
	var _pips := 2
	var _cap_words := ""
	var _turn_words := ""
	var _font := FontVariation.new()

	func _init() -> void:
		_font.base_font = ThemeDB.fallback_font
		_font.variation_embolden = 0.5
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_lines.material = ArenaSymbols.LINE_MATERIAL
		_lines.draw.connect(_draw_lines)
		# The pencil's lines lie under the pips' ink and the arrows' words.
		_lines.show_behind_parent = true
		add_child(_lines)
		resized.connect(func() -> void: _lines.size = size)

	func show_craving(craving: int, pips: int, cap: int, turn: String) -> void:
		_craving = craving
		_pips = maxi(pips, 1)
		_cap_words = Text.say("hover.gauge_note.at_cap", {"cap": cap})
		_turn_words = turn
		var turn_w := _font.get_string_size(_turn_words, HORIZONTAL_ALIGNMENT_LEFT, -1.0, LABEL_SIZE).x
		var arrow := maxf(ARROW, turn_w + 12.0)
		custom_minimum_size = Vector2(_side() * 2.0 + arrow * 2.0 + _pips_w() + GAP * 5.0, 40.0)
		queue_redraw()
		_lines.queue_redraw()

	func _pips_w() -> float:
		return ArenaSymbols.PIP_PITCH * (_pips - 1) + ArenaSymbols.PIP_R * 2.0

	# The room each end's tallies take.
	func _side() -> float:
		return ArenaSymbols._tally_x(_pips - 1, ArenaSymbols.TALLY_PITCH, ArenaSymbols.TALLY_GAP) + 4.0

	func _y() -> float:
		return size.y - ArenaSymbols.TALLY_H * 0.5 - 4.0

	func _first_pip() -> Vector2:
		return Vector2(size.x * 0.5 - _pips_w() * 0.5 + ArenaSymbols.PIP_R, _y())

	func _pip(k: int) -> Vector2:
		return _first_pip() + Vector2(k * ArenaSymbols.PIP_PITCH, 0.0)

	# The two arrows' ends, from the pips outward: [Habit's from, Habit's to, Temper's from, Temper's to].
	func _arrows() -> PackedVector2Array:
		var y := _y()
		var left := _first_pip().x - ArenaSymbols.PIP_R - GAP
		var right := _pip(_pips - 1).x + ArenaSymbols.PIP_R + GAP
		return PackedVector2Array([Vector2(left, y), Vector2(_side() + GAP * 1.5, y),
				Vector2(right, y), Vector2(size.x - _side() - GAP * 1.5, y)])

	func _draw_lines() -> void:
		var pencil := Pencil.new(7)
		var top := _y() - ArenaSymbols.TALLY_H * 0.5
		# The pips' rims, as the gauge draws them.
		pencil.colour = ArenaSymbols.FRAME
		for k in _pips:
			pencil.stroke(ArenaSymbols._circle(_pip(k), ArenaSymbols.PIP_R, 12), 1.4, 0.25)
		# The two arrows, in the colour of where they go.
		var ends := _arrows()
		for i in 2:
			var from := ends[i * 2]
			var to := ends[i * 2 + 1]
			pencil.colour = ArenaSymbols.HABIT if i == 0 else ArenaSymbols.TEMPER
			pencil.stroke(PackedVector2Array([from, to]), 1.7, 0.3)
			var back := (from - to).normalized() * 6.0
			pencil.stroke(PackedVector2Array([to + back + back.orthogonal() * 0.7, to, to + back - back.orthogonal() * 0.7]),
					1.5, 0.2)
		pencil.draw(_lines)
		# One Habit tally at the left, Temper's at the right: one for each pip.
		var habit := Pencil.new(17)
		habit.colour = ArenaSymbols.HABIT
		habit.stroke(ArenaSymbols._tally_path_at(Vector2(4.0, top), 0, ArenaSymbols.TALLY_PITCH,
				ArenaSymbols.TALLY_GAP, ArenaSymbols.TALLY_H, 1.0, 1.0), 2.2, 0.25)
		habit.draw(_lines)
		for n in _pips:
			var temper := Pencil.new(27 + n)
			temper.colour = ArenaSymbols.TEMPER
			temper.stroke(ArenaSymbols._tally_path_at(Vector2(size.x - _side() + 1.0, top), n, ArenaSymbols.TALLY_PITCH,
					ArenaSymbols.TALLY_GAP, ArenaSymbols.TALLY_H, 1.0, 1.0), 2.2, 0.25)
			temper.draw(_lines)

	func _draw() -> void:
		for k in _pips:
			if k < _craving:
				draw_circle(_pip(k), ArenaSymbols.PIP_R - 1.1, ArenaSymbols.INK)
		var ends := _arrows()
		var lift := Vector2(0.0, -8.0)
		for i in 2:
			var words := _cap_words if i == 0 else _turn_words
			var mid := ends[i * 2].lerp(ends[i * 2 + 1], 0.5)
			var w := _font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1.0, LABEL_SIZE).x
			draw_string(_font, mid + lift - Vector2(w * 0.5, 0.0), words, HORIZONTAL_ALIGNMENT_LEFT, -1.0, LABEL_SIZE,
					ArenaSymbols.HABIT if i == 0 else ArenaSymbols.TEMPER)
