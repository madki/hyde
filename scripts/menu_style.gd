class_name MenuStyle
## The one source of the menus' look: menus, settings and every button outside the arena.
## Read as Palette is: colours and sizes are constants, the faces come from `font`, and the
## marks (rule, quiet rule, diamond, band) are drawn on any CanvasItem from its `_draw()`.
##
##   MenuStyle.draw_band(self, Rect2(0, 0, 300, 64), MenuStyle.VEIL, 52.0, 8.0)
##   MenuStyle.draw_rule(self, Vector2(52, 8), Vector2(248, 8))
##   MenuStyle.draw_diamond(self, Vector2(70, 32), Palette.JEKYLL)
##   MenuStyle.draw_label(self, Vector2(150, 32), "Begin", MenuStyle.Style.PLATE, Palette.CHALK)
##
## Sizes are for the game's 1152 x 648 base. Nothing here is a picture.

## The seven text styles. Capitals are pressed (plate, row, tag, heading); sentence case is
## read (name, value, hint). NUMBER is the upright face for the numbers inside a value.
enum Style { PLATE, ROW, TAG, HEADING, NAME, VALUE, HINT, NUMBER }

## The pool under a menu's rows; the band behind a plate.
const VEIL := Color(Palette.NIGHT_1, 0.66)
## A sheet with settings or reading on it; the band of a chosen plate.
const VEIL_DEEP := Color(Palette.NIGHT_1, 0.86)
## Over the whole screen behind a sheet.
const SCRIM := Color(Palette.OUTLINE, 0.6)

## Diamonds, tails and bands move over this long, easing out. See `motion_time`.
const MOTION := 0.14

const RULE_WIDTH := 1.5 # the cyan-to-magenta rule
const QUIET_RULE_WIDTH := 1.0 # a quiet rule, in Palette.RULE
const DIAMOND_SIZE := 14.0 # a diamond's width and height, corner to corner
const DIAMOND_LINE := 1.2 # the width of its six lines
const SHADOW := Vector2(0.0, 1.0) # every label on a veil or band: OUTLINE, this far down

const _REGULAR: FontFile = preload("res://fonts/LibreBaskerville.ttf")
const _ITALIC: FontFile = preload("res://fonts/LibreBaskerville-Italic.ttf")

# Per style: size in px, weight (400 or 700), italic, letter spacing in em, capitals.
const _STYLES := {
	Style.PLATE: [16, 700, false, 0.12, true],
	Style.ROW: [16, 400, false, 0.12, true],
	Style.TAG: [12, 400, false, 0.14, true],
	Style.HEADING: [22, 400, false, 0.12, true],
	Style.NAME: [17, 400, false, 0.01, false],
	Style.VALUE: [15, 400, true, 0.01, false],
	Style.HINT: [13, 400, true, 0.01, false],
	Style.NUMBER: [15, 400, false, 0.01, false],
}

static var _fonts := {}


## The face for a style, with its weight and letter spacing set. Draw it at `size(style)`.
static func font(style: Style) -> Font:
	if _fonts.has(style):
		return _fonts[style]
	var s: Array = _STYLES[style]
	var face := FontVariation.new()
	face.base_font = _ITALIC if s[2] else _REGULAR
	# The weight axis by its tag: Godot does not read the tag's name as a string key.
	face.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): s[1]}
	# Godot spaces glyphs in whole pixels: the nearest to the style's em.
	face.spacing_glyph = roundi(float(s[0]) * float(s[3]))
	_fonts[style] = face
	return face


## The style's size in px.
static func size(style: Style) -> int:
	return _STYLES[style][0]


## Whether the style is set in capitals.
static func capitals(style: Style) -> bool:
	return _STYLES[style][4]


## The words as the style sets them: in capitals for a pressed style, as given otherwise.
static func cased(style: Style, words: String) -> String:
	return words.to_upper() if capitals(style) else words


## How wide the words are in the style, cased as it sets them.
static func width(style: Style, words: String) -> float:
	return font(style).get_string_size(cased(style, words), HORIZONTAL_ALIGNMENT_LEFT, -1, size(style)).x


## The time a change of state takes: MOTION, or none while flashes are reduced.
static func motion_time() -> float:
	return 0.0 if ArenaPace.reduce_flashes else MOTION


## Draws words in a style with their OUTLINE shadow 1 px down. `at` is the middle of the
## line's height; `align` places the words' left end (LEFT), middle (CENTER) or right end
## (RIGHT) on `at.x`.
static func draw_label(canvas: CanvasItem, at: Vector2, words: String, style: Style, colour: Color,
		align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	var face := font(style)
	var px := size(style)
	var text := cased(style, words)
	var w := face.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var x := at.x
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		x -= w * 0.5
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		x -= w
	# Centre on the capitals' height, so capitals and sentence case sit alike on a line.
	var baseline := at.y + _cap_height(face, px) * 0.5
	var shadow := Color(Palette.OUTLINE, colour.a)
	canvas.draw_string(face, Vector2(x, baseline) + SHADOW, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, shadow)
	canvas.draw_string(face, Vector2(x, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, colour)


## The rule: 1.5 px, JEKYLL at `from` to HYDE at `to`, whatever its length. `alpha` fades it.
static func draw_rule(canvas: CanvasItem, from: Vector2, to: Vector2, alpha := 1.0) -> void:
	canvas.draw_polyline_colors(PackedVector2Array([from, to]),
			PackedColorArray([Color(Palette.JEKYLL, alpha), Color(Palette.HYDE, alpha)]), RULE_WIDTH, true)


## A quiet rule: 1 px in RULE (or `colour`).
static func draw_quiet_rule(canvas: CanvasItem, from: Vector2, to: Vector2, colour := Palette.RULE) -> void:
	canvas.draw_line(from, to, colour, QUIET_RULE_WIDTH, true)


## The diamond: a square on its corner, cut in four by a cross joining the middles of its
## sides; six lines. JEKYLL left of a label, HYDE right of it. Means chosen, or on.
static func draw_diamond(canvas: CanvasItem, centre: Vector2, colour: Color, side := DIAMOND_SIZE) -> void:
	var h := side * 0.5
	var top := centre + Vector2(0.0, -h)
	var right := centre + Vector2(h, 0.0)
	var bottom := centre + Vector2(0.0, h)
	var left := centre + Vector2(-h, 0.0)
	_draw_outline(canvas, top, right, bottom, left, colour)
	# The cross joins the middles of the four sides.
	canvas.draw_line((top + left) * 0.5, (right + bottom) * 0.5, colour, DIAMOND_LINE, true)
	canvas.draw_line((top + right) * 0.5, (left + bottom) * 0.5, colour, DIAMOND_LINE, true)


## The bare stroke: the diamond's outline only, in CHALK_3 (or `colour`). Means off.
static func draw_bare_diamond(canvas: CanvasItem, centre: Vector2, colour := Palette.CHALK_3,
		side := DIAMOND_SIZE) -> void:
	var h := side * 0.5
	_draw_outline(canvas, centre + Vector2(0.0, -h), centre + Vector2(h, 0.0), centre + Vector2(0.0, h),
			centre + Vector2(-h, 0.0), colour)


## A solid diamond, filled in `colour`: a slider's thumb.
static func draw_solid_diamond(canvas: CanvasItem, centre: Vector2, colour: Color, side := 10.0) -> void:
	var h := side * 0.5
	canvas.draw_colored_polygon(PackedVector2Array([centre + Vector2(0.0, -h), centre + Vector2(h, 0.0),
			centre + Vector2(0.0, h), centre + Vector2(-h, 0.0)]), colour)


## The band: a dark ground with no edge. `rect` is its whole reach; it is `colour` at full
## strength inside, and fades to nothing over `fade_x` at each end and `fade_y` over its top
## and bottom. A plate's band: rect 52 px past each end, fade_x 52, fade_y 8. A menu's veil:
## fade_x 20% of the width, fade_y 26.
static func draw_band(canvas: CanvasItem, rect: Rect2, colour: Color, fade_x: float, fade_y: float) -> void:
	var fx := minf(fade_x, rect.size.x * 0.5)
	var fy := minf(fade_y, rect.size.y * 0.5)
	var xs := [rect.position.x, rect.position.x + fx, rect.end.x - fx, rect.end.x]
	var ys := [rect.position.y, rect.position.y + fy, rect.end.y - fy, rect.end.y]
	var clear := Color(colour, 0.0)
	for j in 3:
		for i in 3:
			var corners := PackedVector2Array([Vector2(xs[i], ys[j]), Vector2(xs[i + 1], ys[j]),
					Vector2(xs[i + 1], ys[j + 1]), Vector2(xs[i], ys[j + 1])])
			if is_zero_approx(xs[i + 1] - xs[i]) or is_zero_approx(ys[j + 1] - ys[j]):
				continue
			var colours := PackedColorArray()
			for k in 4:
				var ci: int = i + (1 if k == 1 or k == 2 else 0)
				var cj: int = j + (1 if k >= 2 else 0)
				var inner := (ci == 1 or ci == 2) and (cj == 1 or cj == 2)
				colours.append(colour if inner else clear)
			canvas.draw_polygon(corners, colours)


static func _draw_outline(canvas: CanvasItem, top: Vector2, right: Vector2, bottom: Vector2, left: Vector2,
		colour: Color) -> void:
	canvas.draw_polyline(PackedVector2Array([top, right, bottom, left, top]), colour, DIAMOND_LINE, true)


static func _cap_height(face: Font, px: int) -> float:
	# Libre Baskerville's capitals stand at about 0.7 of its ascent.
	return face.get_ascent(px) * 0.7
