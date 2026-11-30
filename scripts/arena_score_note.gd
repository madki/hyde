class_name ArenaScoreNote
extends VBoxContainer
## What a Root scores, for a note the pointer opens, in three lines, in the sizes and colours
## the scoring uses (ArenaPop): its chips side by side, its own in its man's colour and then
## those its gauges add; the mult its gauge pays, and in chalk which Roots pay it; and, in chalk,
## what the Root's chips come to now. A gauge at 0 keeps its parts, faint, at +0.
##
## It is given a symbol and a side, not a card, so that a gauge can show it too: `show_root`
## takes the symbol's row of RulesView.table().symbols and the run's dials, and works out no
## rule of its own.

## How strongly a part at +0 shows.
const FAINT := 0.5
## The room between the lines, and between the chips on their line.
const GAP := 4
const CHIPS_GAP := 12

var _chalk := FontVariation.new()


func _init() -> void:
	_chalk.base_font = ThemeDB.fallback_font
	_chalk.variation_embolden = 0.5
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", GAP)


## Shows the Root of `sym` on its Ink or its Paper side. `gauges` is the symbol's row of
## RulesView.table().symbols ({craving, habit, temper, paper_chips, ink_chips}), `d` the run's dials.
func show_root(sym: String, ink: bool, gauges: Dictionary, d: RulesDials) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var row := "habit" if ink else "temper"
	var points := int(gauges[row])
	var man := ArenaPop.man(ink)
	var tint := Palette.HABIT if ink else Palette.TEMPER
	var chips := _row(CHIPS_GAP)
	chips.add_child(_pop("+%d" % d.root_chips, man, ArenaPop.NUMBER_SIZE, true))
	if ink:
		# In a play Craving's chips rise inside the Root's own: here they stand apart.
		var craving := d.craving_chips * int(gauges.craving)
		chips.add_child(_pop(Text.say("hover.score.craving", {"chips": craving}), man, ArenaPop.WORDS_SIZE, craving > 0))
	var each: int = d.habit_chips if ink else d.temper_chips
	chips.add_child(_pop(Text.say("notices.pop." + row, {"chips": each * points}), tint, ArenaPop.WORDS_SIZE, points > 0))
	add_child(chips)
	var mult := _row(0)
	mult.add_child(_pop(Text.say("notices.pop.mult", {"mult": (d.habit_mult if ink else d.temper_mult) * points}),
			tint, ArenaPop.NUMBER_SIZE, points > 0))
	mult.add_child(_words(Text.say("hover.score.mult." + row, {"root": RulesConfig.root_name(sym, ink)})))
	add_child(mult)
	add_child(_words(Text.say("hover.score.total", {"chips": int(gauges.ink_chips if ink else gauges.paper_chips)})))


# A line of parts side by side, in the note's middle, their feet level.
func _row(gap: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", gap)
	return row


# One pop at rest, as ArenaPop writes it; one that pays nothing yet is faint.
func _pop(words: String, colour: Color, font_size: int, pays: bool) -> Label:
	var label := Label.new()
	label.text = words
	ArenaPop.dress(label, colour, font_size)
	label.size_flags_vertical = Control.SIZE_SHRINK_END
	label.modulate.a = 1.0 if pays else FAINT
	return label


# Words in chalk, at the size of a note's.
func _words(words: String) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = words
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.size_flags_vertical = Control.SIZE_SHRINK_END
	label.add_theme_font_override("font", _chalk)
	label.add_theme_font_size_override("font_size", ArenaViews.NOTE_SIZE)
	label.add_theme_color_override("font_color", Palette.CHALK)
	return label
