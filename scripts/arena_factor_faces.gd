class_name ArenaFactorFaces
extends Control
## A Factor's two faces, for the note the pointer opens: Jekyll's on the left and Hyde's on the
## right, always in that order, each drawn as the card is for that man (ArenaCard: his name for
## it, what it does for him, its band) and each under the man's name, written as his title is
## on a card: Jekyll's upright and in capitals, Hyde's slanted and heavier, each in his own light.
##
## The face of the man at the table is whole; the other is dimmed a little, and a small arrow
## goes from the first to the second: a shift turns the card. `show_factor` takes the card's
## face as the man at the table reads it (RulesView.entry), the run's dials and the stance.

## How large each face is drawn, against the card in the hand.
const CARD_SCALE := 1.0
## How strongly the face of the man not at the table shows.
const DIMMED := 0.55
## The room between the two faces, where the arrow lies, and the arrow's length and head.
const BETWEEN := 40.0
const ARROW := 24.0
const ARROW_HEAD := 6.0
const ARROW_WIDTH := 2.0
## The man's name over his face: its size, and the room under it.
const NAME_SIZE := 15
const NAME_GAP := 4.0

var _names: Array[Label] = []
var _cards: Array[ArenaCard] = []
var _upright := FontVariation.new()
var _slanted := FontVariation.new()
## True while Hyde has the table: the arrow goes from his face to Jekyll's.
var _hyde_at_table := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The faces of a card's title (ArenaCard): upright for Jekyll, slanted for Hyde.
	for face: FontVariation in [_upright, _slanted]:
		face.base_font = ThemeDB.fallback_font
	_upright.variation_embolden = ArenaCard.TITLE_WEIGHT
	_slanted.variation_embolden = ArenaCard.HYDE_TITLE_WEIGHT
	_slanted.variation_transform = ArenaCard.LEAN
	var card_size := ArenaCard.SIZE * CARD_SCALE
	var name_height := ceilf(_upright.get_height(NAME_SIZE))
	for i in 2:
		var hyde := i == 1
		var left := (card_size.x + BETWEEN) * i
		var label := Label.new()
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_override("font", _slanted if hyde else _upright)
		label.add_theme_font_size_override("font_size", NAME_SIZE)
		label.add_theme_color_override("font_color", Palette.HYDE if hyde else Palette.JEKYLL)
		var said := Text.say("hover.card.face." + ("hyde" if hyde else "jekyll"))
		label.text = said if hyde else said.to_upper()
		label.position = Vector2(left, 0.0)
		label.size = Vector2(card_size.x, name_height)
		add_child(label)
		_names.append(label)
		var card := ArenaCard.new()
		card.scale = Vector2.ONE * CARD_SCALE
		card.position = Vector2(left, name_height + NAME_GAP)
		add_child(card)
		_cards.append(card)
	custom_minimum_size = Vector2(card_size.x * 2.0 + BETWEEN, name_height + NAME_GAP + card_size.y)
	size = custom_minimum_size


## Shows the Factor of `entry` (RulesView.entry, read by the man at the table) with both its
## faces. `d` is the run's dials, `stance` the man at the table: "jekyll" or "hyde".
func show_factor(entry: Dictionary, d: RulesDials, stance: String) -> void:
	_hyde_at_table = stance == "hyde"
	var key: String = entry.key
	for i in 2:
		var man := "hyde" if i == 1 else "jekyll"
		var card := _cards[i]
		card.rng_seed = int(entry.id) * 7 + 3
		card.show_face(key, man == "hyde", RulesConfig.factor_name(key, man), int(entry.chips),
				RulesConfig.factor_text(key, man, d), int(entry.get("base", -1)))
		var at_table := man == stance
		var tone := Color.WHITE if at_table else Color(1.0, 1.0, 1.0, DIMMED)
		card.modulate = tone
		_names[i].modulate = tone
	queue_redraw()


# The arrow, in the room between the faces at the cards' middle height, from the face of the
# man at the table to the other, in his light.
func _draw() -> void:
	var card_size := ArenaCard.SIZE * CARD_SCALE
	var y := _cards[0].position.y + card_size.y * 0.5
	var middle := card_size.x + BETWEEN * 0.5
	var way := -1.0 if _hyde_at_table else 1.0
	var from := Vector2(middle - way * ARROW * 0.5, y)
	var to := Vector2(middle + way * ARROW * 0.5, y)
	var colour := Palette.HYDE if _hyde_at_table else Palette.JEKYLL
	draw_line(from, to - Vector2(way * ARROW_WIDTH, 0.0), colour, ARROW_WIDTH, true)
	draw_colored_polygon(PackedVector2Array([to,
			to + Vector2(-way * ARROW_HEAD * 1.4, -ARROW_HEAD),
			to + Vector2(-way * ARROW_HEAD * 1.4, ARROW_HEAD)]), colour)
