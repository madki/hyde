class_name ChalkButton
extends Button
## A button of the arena's page: a drawn box in the sans with its word, upright while Jekyll
## has the table and leaning forward while Hyde has it (`lean`). Leaning, the box is a
## parallelogram whose top edge is shifted right by SLANT of its height, the word leans with it
## and is heavier, and clicks land on the box as drawn. Off, it draws a dashed edge round its
## box. Its look at rest, under the pointer and pressed is set by ArenaControls.dress_dark and
## the controls' own dressing, which skew the boxes to match `lean`.

## The lean of a Hyde button: the same slope as Hyde's words on his cards.
const SLANT := ArenaCard.SLANT
## An off button's dashed edge: dash length and width, in pixels.
const DASH := 6.0
const DASH_WIDTH := 2.0

## The word's face: upright, and leaning and heavier for Hyde.
var upright_face := FontVariation.new()
var leaning_face := FontVariation.new()
## True while Hyde has the table.
var leaning := false


func _init(weight := 0.9, hyde_weight := 1.5) -> void:
	focus_mode = Control.FOCUS_NONE
	upright_face.base_font = ThemeDB.fallback_font
	upright_face.variation_embolden = weight
	leaning_face.base_font = ThemeDB.fallback_font
	leaning_face.variation_embolden = hyde_weight
	leaning_face.variation_transform = ArenaCard.LEAN
	add_theme_font_override("font", upright_face)
	draw.connect(_draw_dashes)


## Leans the button (Hyde has the table) or stands it upright: box, word and hit area.
func lean(on: bool) -> void:
	leaning = on
	add_theme_font_override("font", leaning_face if on else upright_face)
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		if has_theme_stylebox_override(state):
			var box := get_theme_stylebox(state) as StyleBoxFlat
			if box:
				box.skew = skew()
	queue_redraw()


## The skew a StyleBoxFlat takes to draw this button's box.
func skew() -> Vector2:
	# A positive skew shifts the box's top edge to the right.
	return Vector2(SLANT if leaning else 0.0, 0.0)


## The corners of `rect` (in the button's own space or the parent's), leaning as the button
## does round the middle of its height: top left, top right, bottom right, bottom left.
func corners(rect: Rect2) -> PackedVector2Array:
	var shift := SLANT * rect.size.y * 0.5 if leaning else 0.0
	return PackedVector2Array([
		Vector2(rect.position.x + shift, rect.position.y),
		Vector2(rect.end.x + shift, rect.position.y),
		Vector2(rect.end.x - shift, rect.end.y),
		Vector2(rect.position.x - shift, rect.end.y),
	])


func _has_point(point: Vector2) -> bool:
	if point.y < 0.0 or point.y > size.y:
		return false
	var shift := SLANT * (size.y * 0.5 - point.y) if leaning else 0.0
	return point.x - shift >= 0.0 and point.x - shift <= size.x


## Draws an off button's dashed edge over its box.
func _draw_dashes() -> void:
	if not disabled:
		return
	var r := Rect2(Vector2.ONE * DASH_WIDTH * 0.5, size - Vector2.ONE * DASH_WIDTH)
	var c := corners(r)
	for i: int in 4:
		draw_dashed_line(c[i], c[(i + 1) % 4], Palette.CHALK_3, DASH_WIDTH, DASH)
