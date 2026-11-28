extends Node
## Bakes the game's name for the title street, art/bg/title_wordmark.png: the name in two faces
## (a pen-drawn display face, then the italic of a book serif), a small line under it and a plate under that. Desktop
## only; run it with tools/bake_wordmark.sh.
##
## The sheet holds drawing data as the figure layers' sheets do (studio/figure_data.gdshaderinc),
## which shaders/wordmark.gdshader lights in the game:
##
##   R = form shading (0.3 = faces down .. 1 = faces up)
##   G = light from the key lamp's side, to the left and a little above
##   B = light from the wall lanterns' side, to the right and a little below
##   A = how much of the pixel the letters cover; RGB are scaled by it
##
## How the letters get their body: the text is drawn flat with the fonts, each pixel is given
## its distance to the letter's edge, and that distance is raised into a rounded bevel, as if
## the letters were cut from something thick. The slope of the bevel says which way each
## pixel faces, and so how much of each lamp's light it catches. The faces of the letters hold
## the key lamp's light on the left of the name and the lanterns' on the right, turning where
## the upright cut gives way to the italic; the bevels catch whichever lamp they face, wherever
## they are.
##
## Everything is worked out at twice the sheet's size and halved at the end.
## `--frames=/abs/dir` also writes the flat drawing and the sheet's light on black.

const OUT := "res://art/bg/title_wordmark.png"
const DISPLAY := "res://studio/fonts/AlmendraDisplay-Regular.ttf" # the name's first half
const UPRIGHT := "res://studio/fonts/EBGaramond.ttf" # the small letters
const ITALIC := "res://studio/fonts/EBGaramond-Italic.ttf"

const WORK := Vector2i(2048, 1024) # twice the sheet
const NAME_UPRIGHT := "Dvan"
const NAME_ITALIC := "dva"
const SAYING := "/ˈdvʌn.dvə/ · n. Two opposing natures bound in one vessel."
const PLATE := "CASE I: JEKYLL & HYDE"

# The layout, in pixels of the working size.
const NAME_WIDTH := 1700.0
const NAME_WEIGHT := 500 # of the italic
const DISPLAY_SIZE := 1.0 # how large the first half is set, next to the italic
const DISPLAY_EMBOLDEN := 0.35 # how much its thin strokes are thickened, to hold the light
const NAME_BASE := 470.0 # baselines, from the top
const NAME_GAP := -6.0 # between the upright cut and the italic
const SAYING_BASE := 610.0
const SAYING_WIDTH := 1560.0
const PLATE_BASE := 850.0
const PLATE_SIZE := 80
const PLATE_SPACING := 7
const RULE := 3.5 # thickness of the plate's lines

# The body.
const NAME_BEVEL := 15.0 # how far in from the edge the name's bevel reaches
const SMALL_BEVEL := 2.5 # the same for the small letters
const BEVEL_RISE := 1.6 # how steep the bevel is
const TURN := 0.2 # how far each side of the join the faces' colour turns, as a share of the width
# Where the light comes from: x to the right, y down, z towards the eye.
const KEY_FROM := Vector3(-0.78, -0.36, 0.5)
const WALL_FROM := Vector3(0.8, 0.3, 0.5)
const FACE := 0.62 # how much light the name's faces hold
const SMALL := 0.66 # how much of each lamp the small letters hold: both, so they are pale
const BAND := 0.3 # how dark the band behind the plate is

var _viewport: SubViewport
var _canvas: Control
var _upright: Font
var _italic: Font
var _name_font: FontVariation
var _name_italic: FontVariation
var _join := 0.0 # where the upright cut gives way to the italic, in working pixels
var _plate_width := 0.0


func _ready() -> void:
	_upright = load(UPRIGHT)
	_italic = load(ITALIC)
	for ch in SAYING + PLATE + NAME_UPRIGHT:
		if not _upright.has_char(ch.unicode_at(0)) and ch != "ʌ":
			push_warning("the upright font has no '%s'" % ch)
	_name_font = FontVariation.new()
	_name_font.base_font = load(DISPLAY)
	_name_font.variation_embolden = DISPLAY_EMBOLDEN
	_name_italic = _weighted(_italic, NAME_WEIGHT)

	_viewport = SubViewport.new()
	_viewport.size = WORK
	_viewport.transparent_bg = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_viewport)
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.size = WORK
	_viewport.add_child(black)
	_canvas = Control.new()
	_canvas.size = WORK
	_canvas.draw.connect(_paint)
	_viewport.add_child(_canvas)
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var flat := _viewport.get_texture().get_image()
	flat.convert(Image.FORMAT_RGBA8)
	if Shot.arg("frames") != "":
		flat.save_png(Shot.arg("frames").path_join("wordmark_flat.png"))

	var sheet := _light(flat)
	sheet.shrink_x2()
	sheet.save_png(OUT)
	if Shot.arg("frames") != "":
		var seen := Image.create(sheet.get_width(), sheet.get_height(), false, Image.FORMAT_RGB8)
		for y in sheet.get_height():
			for x in sheet.get_width():
				var c := sheet.get_pixel(x, y)
				seen.set_pixel(x, y, Color(c.r, c.g, c.b))
		seen.save_png(Shot.arg("frames").path_join("wordmark_light.png"))
	print("the upright cut gives way to the italic at x = %.3f of the sheet" % (_join / WORK.x))
	print("baked ", OUT)
	get_tree().quit()


func _weighted(font: Font, weight: int) -> FontVariation:
	var v := FontVariation.new()
	v.base_font = font
	v.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
	return v


# The flat drawing. Red = the name, green = the small letters, blue = the plate's lines.
func _paint() -> void:
	var c := _canvas
	var mid := WORK.x * 0.5

	# The name: sized to its width, the two cuts set close.
	var probe := 400
	var w := _name_font.get_string_size(NAME_UPRIGHT, HORIZONTAL_ALIGNMENT_LEFT, -1, int(probe * DISPLAY_SIZE)).x \
			+ _name_italic.get_string_size(NAME_ITALIC, HORIZONTAL_ALIGNMENT_LEFT, -1, probe).x
	var px := int(probe * NAME_WIDTH / w)
	var first_px := int(px * DISPLAY_SIZE)
	var first := _name_font.get_string_size(NAME_UPRIGHT, HORIZONTAL_ALIGNMENT_LEFT, -1, first_px).x
	var second := _name_italic.get_string_size(NAME_ITALIC, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var left := mid - (first + NAME_GAP + second) * 0.5
	_join = left + first + NAME_GAP * 0.5
	c.draw_string(_name_font, Vector2(left, NAME_BASE), NAME_UPRIGHT, HORIZONTAL_ALIGNMENT_LEFT, -1, first_px, Color.RED)
	c.draw_string(_name_italic, Vector2(left + first + NAME_GAP, NAME_BASE), NAME_ITALIC,
			HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color.RED)

	# The small line. The font has no turned v, which is what it is: a v, turned.
	var green := Color(0.0, 1.0, 0.0)
	var said_w := _saying_width(probe)
	var said_px := int(probe * SAYING_WIDTH / said_w)
	var at := Vector2(mid - _saying_width(said_px) * 0.5, SAYING_BASE)
	for part in _saying_parts():
		var part_w := _upright.get_string_size("v" if part == "ʌ" else part, HORIZONTAL_ALIGNMENT_LEFT, -1, said_px).x
		if part == "ʌ":
			var x_height := _x_height(said_px)
			c.draw_set_transform(at + Vector2(part_w, -x_height), PI)
			c.draw_string(_upright, Vector2.ZERO, "v", HORIZONTAL_ALIGNMENT_LEFT, -1, said_px, green)
			c.draw_set_transform(Vector2.ZERO)
		else:
			c.draw_string(_upright, at, part, HORIZONTAL_ALIGNMENT_LEFT, -1, said_px, green)
		at.x += part_w

	# The plate: capitals, spaced, between two lines, with a lattice and a tail at each end.
	var plate_font := FontVariation.new()
	plate_font.base_font = _upright
	plate_font.spacing_glyph = PLATE_SPACING
	_plate_width = plate_font.get_string_size(PLATE, HORIZONTAL_ALIGNMENT_LEFT, -1, PLATE_SIZE).x
	c.draw_string(plate_font, Vector2(mid - _plate_width * 0.5, PLATE_BASE), PLATE,
			HORIZONTAL_ALIGNMENT_LEFT, -1, PLATE_SIZE, green)
	var blue := Color(0.0, 0.0, 1.0)
	var caps := PLATE_SIZE * 0.65
	var top := PLATE_BASE - caps - 30.0
	var bottom := PLATE_BASE + 30.0
	var reach := _plate_width * 0.5 + 190.0
	c.draw_line(Vector2(mid - reach, top), Vector2(mid + reach, top), blue, RULE, true)
	c.draw_line(Vector2(mid - reach, bottom), Vector2(mid + reach, bottom), blue, RULE, true)
	var centre_y := PLATE_BASE - caps * 0.5
	for side: float in [-1.0, 1.0]:
		var ox := mid + side * (_plate_width * 0.5 + 95.0)
		var r := 26.0
		for i in [-1, 0, 1]:
			var o := Vector2(ox + i * 22.0, centre_y)
			c.draw_line(o + Vector2(-r, -r), o + Vector2(r, r), blue, RULE, true)
			c.draw_line(o + Vector2(-r, r), o + Vector2(r, -r), blue, RULE, true)
		c.draw_line(Vector2(ox + side * 62.0, centre_y), Vector2(ox + side * 250.0, centre_y), blue, RULE, true)


func _saying_parts() -> PackedStringArray:
	var at := SAYING.find("ʌ")
	return PackedStringArray([SAYING.substr(0, at), "ʌ", SAYING.substr(at + 1)])


func _saying_width(px: int) -> float:
	var w := 0.0
	for part in _saying_parts():
		w += _upright.get_string_size("v" if part == "ʌ" else part, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	return w


# The height of the small letters: EB Garamond's x-height is 0.4 of its size.
func _x_height(px: int) -> float:
	return px * 0.4


# The sheet at the working size, from the flat drawing.
func _light(flat: Image) -> Image:
	var w := flat.get_width()
	var h := flat.get_height()
	var data := flat.get_data()
	var cover := PackedFloat32Array()
	cover.resize(w * h)
	for i in w * h:
		cover[i] = maxf(data[i * 4], maxf(data[i * 4 + 1], data[i * 4 + 2])) / 255.0
	var depth := _depth_in(cover, w, h)

	# The height of the bevel at every pixel.
	var height := PackedFloat32Array()
	height.resize(w * h)
	for i in w * h:
		if cover[i] <= 0.0:
			continue
		var bevel := NAME_BEVEL if data[i * 4] > data[i * 4 + 1] else SMALL_BEVEL
		var t := clampf((depth[i] + cover[i] - 0.5) / bevel, 0.0, 1.0)
		height[i] = bevel * sqrt(1.0 - (1.0 - t) * (1.0 - t)) * BEVEL_RISE

	var key_from := KEY_FROM.normalized()
	var wall_from := WALL_FROM.normalized()
	var key_flat := key_from.z
	var wall_flat := wall_from.z
	var mid := w * 0.5
	var caps := PLATE_SIZE * 0.65
	var band_top := PLATE_BASE - caps - 46.0
	var band_bottom := PLATE_BASE + 46.0
	var band_reach := _plate_width * 0.5 + 330.0
	var out := PackedByteArray()
	out.resize(w * h * 4)
	for y in range(1, h - 1):
		for x in range(1, w - 1):
			var i := y * w + x
			var a := cover[i]
			var band := 0.0
			if y > band_top and y < band_bottom:
				band = BAND * smoothstep(band_reach, band_reach - 240.0, absf(x - mid)) \
						* smoothstep(0.0, 10.0, minf(y - band_top, band_bottom - y))
			if a <= 0.0 and band <= 0.0:
				continue
			var shade := 0.65
			var key := 0.0
			var wall := 0.0
			if a > 0.0:
				var turn := smoothstep(_join - TURN * NAME_WIDTH, _join + TURN * NAME_WIDTH, float(x))
				if data[i * 4 + 2] > 128 and data[i * 4 + 2] > data[i * 4]:
					# The plate's lines: the key lamp's colour on the left half, the lanterns' on the right.
					var half := smoothstep(mid - 120.0, mid + 120.0, float(x))
					key = (1.0 - half) * 0.8
					wall = half * 0.8
				else:
					var n := Vector3(-(height[i + 1] - height[i - 1]) * 0.5,
							-(height[i + w] - height[i - w]) * 0.5, 1.0).normalized()
					shade = 0.3 + 0.7 * clampf(-n.y * 0.6 + 0.5, 0.0, 1.0)
					var k := maxf(n.dot(key_from), 0.0)
					var l := maxf(n.dot(wall_from), 0.0)
					if data[i * 4] > data[i * 4 + 1]:
						# The name: faces that hold one lamp's light, bevels that catch whichever they face.
						key = (1.0 - turn) * FACE * (0.55 + 0.45 * k / key_flat) \
								+ smoothstep(0.72, 0.95, k) * (0.45 + 0.3 * (1.0 - turn))
						wall = turn * FACE * (0.55 + 0.45 * l / wall_flat) \
								+ smoothstep(0.72, 0.95, l) * (0.45 + 0.3 * turn)
					else:
						# The small letters hold both lamps, so they read pale, a little towards
						# the lamp of their side.
						var half := smoothstep(mid - 700.0, mid + 700.0, float(x))
						key = SMALL * (1.15 - 0.3 * half) * (0.7 + 0.3 * k / key_flat)
						wall = SMALL * (0.85 + 0.3 * half) * (0.7 + 0.3 * l / wall_flat)
			# The letters lie over the band.
			var alpha := a + (1.0 - a) * band
			out[i * 4] = int(clampf(shade * a, 0.0, 1.0) * 255.0)
			out[i * 4 + 1] = int(clampf(key, 0.0, 1.0) * a * 255.0)
			out[i * 4 + 2] = int(clampf(wall, 0.0, 1.0) * a * 255.0)
			out[i * 4 + 3] = int(alpha * 255.0)
	return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, out)


# How far inside the drawing each pixel is: its distance to the nearest pixel that is less
# than half covered (0 outside). The exact two-pass distance transform: down the columns, then
# the lower envelope of parabolas along the rows.
func _depth_in(cover: PackedFloat32Array, w: int, h: int) -> PackedFloat32Array:
	var far := 1.0e9
	var g := PackedFloat32Array()
	g.resize(w * h)
	for x in w:
		var run := far
		for y in h:
			run = 0.0 if cover[y * w + x] < 0.5 else run + 1.0
			g[y * w + x] = run
		run = far
		for y in range(h - 1, -1, -1):
			run = 0.0 if cover[y * w + x] < 0.5 else run + 1.0
			g[y * w + x] = minf(g[y * w + x], run)
	var out := PackedFloat32Array()
	out.resize(w * h)
	var v := PackedInt32Array()
	v.resize(w)
	var z := PackedFloat32Array()
	z.resize(w + 1)
	var f := PackedFloat32Array()
	f.resize(w)
	for y in h:
		var row := y * w
		var any := false
		for x in w:
			var d := minf(g[row + x], 30000.0)
			f[x] = d * d
			any = any or d > 0.0
		if not any:
			continue
		var k := 0
		v[0] = 0
		z[0] = -far
		z[1] = far
		for q in range(1, w):
			var s := 0.0
			while true:
				var p := v[k]
				s = ((f[q] + q * q) - (f[p] + p * p)) / (2.0 * q - 2.0 * p)
				if s > z[k]:
					break
				k -= 1
			k += 1
			v[k] = q
			z[k] = s
			z[k + 1] = far
		k = 0
		for q in w:
			while z[k + 1] < q:
				k += 1
			var p := v[k]
			out[row + q] = sqrt((q - p) * (q - p) + f[p])
	return out
