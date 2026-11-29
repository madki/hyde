class_name ArenaScoreNote
extends VBoxContainer
## A still picture of a Root being scored, for a note the pointer opens: the Root's face, drawn
## smaller, and over it what a play would lift off it, at rest, in the sizes and colours the
## scoring uses (ArenaPop): its own chips in its man's colour, the chips its gauges add, and the
## mult its gauge pays, with a short line on which Roots pay it. A gauge at 0 keeps its rows,
## faint, at +0. Under it all, small, what the Root's chips come to now.
##
## It is given a symbol and a side, not a card, so that a gauge can show it too: `show_root`
## takes the symbol's row of RulesView.table().symbols and the run's dials, and works out no
## rule of its own.

## The Root's face is drawn at this scale of a card's own size.
const CARD_SCALE := 0.7
## How strongly a row at +0 shows.
const FAINT := 0.4
## The size of the small writing: the line under a mult, and the total.
const SMALL_SIZE := 12
## The room between the pops, the face and the total.
const GAP := 6

## True to lay the pops beside the face, not over it, where the page has no room for the height.
var wide := false

var _small := FontVariation.new()


func _init() -> void:
	_small.base_font = ThemeDB.fallback_font
	_small.variation_embolden = 0.5
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", GAP)


## Shows the Root of `sym` on its Ink or its Paper side. `gauges` is the symbol's row of
## RulesView.table().symbols ({craving, habit, temper, paper_chips, ink_chips}), `d` the run's dials.
func show_root(sym: String, ink: bool, gauges: Dictionary, d: RulesDials) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var root := RulesConfig.root_name(sym, ink)
	var row := "habit" if ink else "temper"
	var points := int(gauges[row])
	var chips := int(gauges.ink_chips if ink else gauges.paper_chips)
	var man := ArenaPop.man(ink)
	var tint := Palette.HABIT if ink else Palette.TEMPER
	var pops := VBoxContainer.new()
	pops.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pops.alignment = BoxContainer.ALIGNMENT_CENTER
	pops.add_theme_constant_override("separation", 1)
	pops.add_child(_pop("+%d" % d.root_chips, man, ArenaPop.NUMBER_SIZE, true))
	if ink:
		# In a play Craving's chips rise inside the Root's own: here they have their own row.
		var craving := d.craving_chips * int(gauges.craving)
		pops.add_child(_pop(Text.say("hover.score.craving", {"chips": craving}), man, ArenaPop.WORDS_SIZE, craving > 0))
	var each: int = d.habit_chips if ink else d.temper_chips
	pops.add_child(_pop(Text.say("notices.pop." + row, {"chips": each * points}), tint, ArenaPop.WORDS_SIZE, points > 0))
	var mult: int = (d.habit_mult if ink else d.temper_mult) * points
	pops.add_child(_pop(Text.say("notices.pop.mult", {"mult": mult}), tint, ArenaPop.NUMBER_SIZE, points > 0))
	pops.add_child(_line(Text.say("hover.score.mult." + row, {"root": root})))
	var face := _face({"key": sym, "ink": ink, "name": root, "chips": chips, "base": d.root_chips, "gauge": points})
	var total := _line(Text.say("hover.score.total", {"chips": chips}))
	if wide:
		var beside := HBoxContainer.new()
		beside.mouse_filter = Control.MOUSE_FILTER_IGNORE
		beside.add_theme_constant_override("separation", GAP * 2)
		beside.add_child(face)
		pops.add_child(total)
		beside.add_child(pops)
		add_child(beside)
	else:
		add_child(pops)
		add_child(face)
		add_child(total)


# One pop at rest, as ArenaPop writes it; one that pays nothing yet is faint.
func _pop(words: String, colour: Color, font_size: int, pays: bool) -> Label:
	var label := Label.new()
	label.text = words
	ArenaPop.dress(label, colour, font_size)
	label.modulate.a = 1.0 if pays else FAINT
	return label


# A line of small pencilled writing.
func _line(words: String) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = words
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", _small)
	label.add_theme_font_size_override("font_size", SMALL_SIZE)
	label.add_theme_color_override("font_color", ArenaViews.PENCIL)
	return label


# The Root's face as the hand draws it, smaller, in a box of the room it takes.
func _face(data: Dictionary) -> Control:
	var box := Control.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.custom_minimum_size = ArenaCard.SIZE * CARD_SCALE
	box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var card := ArenaCard.new()
	card.show_data(data)
	card.pivot_offset = Vector2.ZERO
	card.scale = Vector2(CARD_SCALE, CARD_SCALE)
	box.add_child(card)
	return box
