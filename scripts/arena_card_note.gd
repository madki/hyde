class_name ArenaCardNote
extends PanelContainer
## The note a card has when the pointer rests on it, on the paper of the story's page
## (StoryPage.paper), written in chalk. A Root's note is what it scores, in three lines
## (ArenaScoreNote): its chips, what its gauges add and the mult they pay. A Factor's is its
## two faces side by side, Jekyll's and Hyde's (ArenaFactorFaces). The hand adds under either,
## in words, why a card cannot be played.
##
## As a node it is the note itself, for a page that has none of its own: `show_card` fills it
## for a card, and `say` puts words alone in, broken into lines no wider than `width`.

## The words are broken into lines no wider than this, in pixels.
var width := 330.0

var _rows := VBoxContainer.new()
var _picture := ArenaScoreNote.new()
var _faces := ArenaFactorFaces.new()
var _words := Label.new()
var _font := FontVariation.new()


func _init() -> void:
	_font.base_font = ThemeDB.fallback_font
	_font.variation_embolden = 0.5
	var box := StoryPage.paper()
	box.set_content_margin_all(12)
	add_theme_stylebox_override("panel", box)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_words.add_theme_font_override("font", _font)
	_words.add_theme_font_size_override("font_size", ArenaViews.NOTE_SIZE)
	_words.add_theme_color_override("font_color", Palette.CHALK)
	_words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows.add_theme_constant_override("separation", 8)
	_picture.visible = false
	_faces.visible = false
	# Centred over a reason wider than the faces.
	_faces.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_rows.add_child(_picture)
	_rows.add_child(_faces)
	_rows.add_child(_words)
	add_child(_rows)


## Fills the note for a card: `entry` is its face (RulesView.entry), `symbols` the gauges of
## RulesView.table().symbols, `stance` the man at the table. `reason`, if any, is written under it.
func show_card(entry: Dictionary, symbols: Dictionary, d: RulesDials, stance: String, reason: String = "") -> void:
	var factor: bool = entry.t == "factor"
	if factor:
		_faces.show_factor(entry, d, stance)
	else:
		_picture.show_root(entry.key, entry.ink, symbols[entry.key], d)
	_picture.visible = not factor
	_faces.visible = factor
	say(reason, true)


## Puts the words in, broken into lines no wider than `width`, and fits the note to them. With
## `pictured` they lie under the card's picture shown last, centred, and may be none.
func say(text: String, pictured: bool = false) -> void:
	if not pictured:
		_picture.visible = false
		_faces.visible = false
	_words.visible = text != ""
	_words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if pictured else HORIZONTAL_ALIGNMENT_LEFT
	var px := ArenaViews.NOTE_SIZE
	var lines := PackedStringArray()
	for said in text.split("\n"):
		var line := ""
		for word in said.split(" ", false):
			var next := word if line == "" else line + " " + word
			if line != "" and _font.get_string_size(next, HORIZONTAL_ALIGNMENT_LEFT, -1.0, px).x > width:
				lines.append(line)
				line = word
			else:
				line = next
		lines.append(line)
	_words.text = "\n".join(lines)
	size = Vector2.ZERO
	reset_size()
