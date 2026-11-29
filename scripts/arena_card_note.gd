class_name ArenaCardNote
extends PanelContainer
## The note a card has when the pointer rests on it, in the look of the page's other notes
## (ArenaViews): cream, pencilled. A Root's note is a picture of it being scored
## (ArenaScoreNote): its chips, what its gauges add and the mult they pay. A Factor's is words,
## 14 px: the other man's reading of it. The hand adds under either, in words, why a card
## cannot be played.
##
## As a node it is the note itself, for a page that has none of its own: `show_card` fills it
## for a card, and `say` puts words alone in, broken into lines no wider than `width`.

## The words are broken into lines no wider than this, in pixels.
var width := 330.0
## True to lay a Root's picture wide and low, for a place with little height.
var wide := false:
	set(value):
		wide = value
		_picture.wide = value

var _rows := VBoxContainer.new()
var _picture := ArenaScoreNote.new()
var _words := Label.new()
var _font := FontVariation.new()


## A Factor's words. `entry` is the card's face (RulesView.entry), `stance` the man at the table.
static func factor_words(entry: Dictionary, d: RulesDials, stance: String) -> String:
	var hyde := stance == "hyde"
	var key: String = entry.key
	var other := "jekyll" if hyde else "hyde"
	var does := RulesConfig.factor_text(key, other, d)
	# The faces turn at a shift: the other man's reading, and what it does for him.
	return Text.say("hover.card.factor.hyde" if hyde else "hover.card.factor.jekyll", {
			"face": RulesConfig.factor_name(key, stance), "other_face": RulesConfig.factor_name(key, other),
			"does": does.left(1).to_lower() + does.substr(1)})


func _init() -> void:
	_font.base_font = ThemeDB.fallback_font
	_font.variation_embolden = 0.5
	var box := StyleBoxFlat.new()
	box.bg_color = ArenaViews.CREAM
	box.border_color = ArenaViews.PENCIL
	box.set_border_width_all(2)
	box.set_corner_radius_all(3)
	box.set_content_margin_all(12)
	box.shadow_color = Color(Palette.OUTLINE, 0.3)
	box.shadow_size = 5
	add_theme_stylebox_override("panel", box)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_words.add_theme_font_override("font", _font)
	_words.add_theme_font_size_override("font_size", ArenaViews.NOTE_SIZE)
	_words.add_theme_color_override("font_color", ArenaViews.PENCIL)
	_words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows.add_theme_constant_override("separation", 8)
	_picture.visible = false
	_rows.add_child(_picture)
	_rows.add_child(_words)
	add_child(_rows)


## Fills the note for a card: `entry` is its face (RulesView.entry), `symbols` the gauges of
## RulesView.table().symbols, `stance` the man at the table. `reason`, if any, is written under it.
func show_card(entry: Dictionary, symbols: Dictionary, d: RulesDials, stance: String, reason: String = "") -> void:
	if entry.t == "factor":
		say(factor_words(entry, d, stance) + ("" if reason == "" else "\n" + reason))
		return
	_picture.show_root(entry.key, entry.ink, symbols[entry.key], d)
	say(reason, true)


## Puts the words in, broken into lines no wider than `width`, and fits the note to them. With
## `pictured` they lie under the Root's picture last shown, centred, and may be none.
func say(text: String, pictured: bool = false) -> void:
	_picture.visible = pictured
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
