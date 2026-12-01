extends Node
## Bakes the game's name for the title street, art/bg/title_wordmark.png: the name as it was
## drawn, a small line under it and a plate under that. Desktop only; run it with
## tools/bake_wordmark.sh.
##
## The sheet holds drawing data as the figure layers' sheets do (studio/figure_data.gdshaderinc),
## which shaders/wordmark.gdshader lights in the game:
##
##   R = form shading (0.3 = faces down .. 1 = faces up)
##   G = light from the key lamp's side, to the left and a little above
##   B = light from the wall lanterns' side, to the right and a little below
##   A = how much of the pixel the letters cover; RGB are scaled by it
##
## The name is not set in a font. It comes as two masks of the drawn letters, in
## studio/wordmark/: name_cover.png, how much of each pixel the letters cover, and
## name_facing.png, which way each facet of a letter faces (red = to the right, green = down,
## blue = towards the eye, each from -1 at 0 to 1 at 255), with no colour of the drawing in
## either. The light is given here: the faces of the letters hold the key lamp's light at the
## left end of the name and the lanterns' at the right, turning from one to the other across
## it, so the name runs from one of the street's colours to the other, whichever face it
## shows; and every facet catches whichever lamp it faces, wherever it is.
##
## How the small letters get their body: the text is drawn flat with the font, each pixel is
## given its distance to the letter's edge, and that distance is raised into a rounded bevel,
## as if the letters were cut from something thick. The slope of the bevel says which way each
## pixel faces, and so how much of each lamp's light it catches.
##
## Everything is worked out at twice the sheet's size and halved at the end.
## `--frames=/abs/dir` also writes the flat drawing and the sheet's light on black.

const OUT := "res://art/bg/title_wordmark.png"
const NAME_COVER := "res://studio/wordmark/name_cover.png"
const NAME_FACING := "res://studio/wordmark/name_facing.png"
const UPRIGHT := "res://studio/fonts/EBGaramond.ttf" # the small letters

const WORK := Vector2i(2048, 1024) # twice the sheet
const SAYING := "/ˈdvʌn.dvə/ · n. Two opposing natures bound in one vessel."
const PLATE := "CASE I: JEKYLL & HYDE"

# The layout, in pixels of the working size.
const NAME_WIDTH := 1700.0 # of the name's masks, margins and all
const NAME_BASE := 470.0 # baselines, from the top
const NAME_BASE_IN_MASK := 0.903 # how far down the masks the name's baseline is
const SAYING_BASE := 610.0
const SAYING_WIDTH := 1560.0
const PLATE_BASE := 850.0
const PLATE_SIZE := 80
const PLATE_SPACING := 7
const RULE := 3.5 # thickness of the plate's lines

# The body.
const SMALL_BEVEL := 2.5 # how far in from the edge the small letters' bevel reaches
const BEVEL_RISE := 1.6 # how steep the bevel is
# Where along the name's masks its colour starts to turn from the key lamp's to the lanterns',
# and where it has turned, as shares of their width.
const TURN_FROM := 0.2
const TURN_TO := 0.7
# How much of each lamp's light a face of the name holds that is turned to that lamp. The
# lanterns' is kept under what the shader blows out to white, so their side stays in colour.
const KEY_FACE := 0.9
const WALL_FACE := 0.68
const UNLIT := 0.5 # how much of that a face keeps that is turned away from its lamp
# How much more a facet holds that faces a lamp squarely: its shine.
const KEY_CATCH := 0.35
const WALL_CATCH := 0.2
const CATCH_ACROSS := 0.3 # how much of the shine is left at the far end of the name from the lamp
# Where the light comes from: x to the right, y down, z towards the eye.
const KEY_FROM := Vector3(-0.78, -0.36, 0.5)
const WALL_FROM := Vector3(0.8, 0.3, 0.5)
const SMALL := 0.66 # how much of each lamp the small letters hold: both, so they are pale
const BAND := 0.3 # how dark the band behind the plate is

var _viewport: SubViewport
var _canvas: Control
var _upright: Font
var _name_rect: Rect2i # where the name's masks lie, in working pixels
var _name_cover: PackedByteArray # the masks at that size, a byte a pixel
var _name_facing: PackedByteArray # three bytes a pixel
var _plate_width := 0.0


func _ready() -> void:
	_upright = load(UPRIGHT)
	for ch in SAYING + PLATE:
		if not _upright.has_char(ch.unicode_at(0)) and ch != "ʌ":
			push_warning("the upright font has no '%s'" % ch)
	_load_name()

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
	print("baked ", OUT)
	get_tree().quit()


# The name's two masks, brought to the size and place they have on the working sheet.
func _load_name() -> void:
	var cover := Image.load_from_file(ProjectSettings.globalize_path(NAME_COVER))
	var facing := Image.load_from_file(ProjectSettings.globalize_path(NAME_FACING))
	var size := Vector2i(int(NAME_WIDTH), roundi(NAME_WIDTH * cover.get_height() / cover.get_width()))
	_name_rect = Rect2i(Vector2i(roundi((WORK.x - size.x) * 0.5),
			roundi(NAME_BASE - NAME_BASE_IN_MASK * size.y)), size)
	cover.convert(Image.FORMAT_L8)
	facing.convert(Image.FORMAT_RGB8)
	for mask: Image in [cover, facing]:
		mask.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
	_name_cover = cover.get_data()
	_name_facing = facing.get_data()


# The flat drawing. Green = the small letters, blue = the plate's lines.
func _paint() -> void:
	var c := _canvas
	var mid := WORK.x * 0.5
	var probe := 400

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
		var t := clampf((depth[i] + cover[i] - 0.5) / SMALL_BEVEL, 0.0, 1.0)
		height[i] = SMALL_BEVEL * sqrt(1.0 - (1.0 - t) * (1.0 - t)) * BEVEL_RISE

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
			var in_name := Vector2i(x, y) - _name_rect.position
			var named := 0.0
			if in_name.x >= 0 and in_name.y >= 0 and in_name.x < _name_rect.size.x \
					and in_name.y < _name_rect.size.y:
				named = _name_cover[in_name.y * _name_rect.size.x + in_name.x] / 255.0
			if a <= 0.0 and band <= 0.0 and named <= 0.0:
				continue
			var shade := 0.65
			var key := 0.0
			var wall := 0.0
			if named > 0.0:
				# The name: faces that hold one lamp's light, more of it the more they are
				# turned to that lamp, and facets that catch whichever lamp they face.
				a = named
				var at := (in_name.y * _name_rect.size.x + in_name.x) * 3
				var n := (Vector3(_name_facing[at], _name_facing[at + 1], _name_facing[at + 2])
						/ 127.5 - Vector3.ONE).normalized()
				var k := maxf(n.dot(key_from), 0.0)
				var l := maxf(n.dot(wall_from), 0.0)
				var turn := smoothstep(TURN_FROM, TURN_TO, float(in_name.x) / _name_rect.size.x)
				shade = 0.3 + 0.7 * clampf(-n.y * 0.6 + 0.5, 0.0, 1.0)
				# Square roots, so the middle of the name, which holds some of both, is no
				# dimmer than its ends.
				key = sqrt(1.0 - turn) * KEY_FACE * lerpf(UNLIT, 1.0, smoothstep(0.1, 0.85, k)) \
						+ smoothstep(0.7, 0.95, k) * KEY_CATCH * lerpf(1.0, CATCH_ACROSS, turn)
				wall = sqrt(turn) * WALL_FACE * lerpf(UNLIT, 1.0, smoothstep(0.1, 0.85, l)) \
						+ smoothstep(0.7, 0.95, l) * WALL_CATCH * lerpf(CATCH_ACROSS, 1.0, turn)
			elif a > 0.0:
				if data[i * 4 + 2] > 128:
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
