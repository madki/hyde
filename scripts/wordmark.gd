class_name Wordmark
extends Control
## The game's name on the title street: letters with body, standing in the street's light as
## the man does. They take the key lamp's colour on one side and the wall lanterns' on the
## other, waver and gutter with the lamps, go dark with them and take the other face's colours
## when the street does.
##
## The letters are a sheet of drawing data, art/bg/title_wordmark.png, baked from the fonts by
## tools/bake_wordmark.sh (studio/wordmark_bake.gd), and lit here by shaders/wordmark.gdshader.
## Nothing of the light is set here: the lamps' colours, their flicker and the look are read
## from the street's own material when the screen opens, and `shift`, `lamps` and `darkness`
## from the street every frame, so the two cannot drift apart. The flicker is worked out from
## the same clock by the same sum, so both waver at the same moment.
##
## The name is placed on the baked picture, not on the screen (`RECT`), so it keeps its place
## over the street in a window of any shape, and slides with the mouse as the man does.
## `--arrange` lets the name and the menu be dragged about, to find their places (TitleArrange).

## Where the sheet lies on the street's baked picture, in its 1920 x 1080 pixels.
const RECT := Rect2(317.0, 128.0, 700.0, 350.0)
## How deep in the street's haze the name stands (0 = at the camera): about where the man is,
## so that both slide alike when the view leans.
const HAZE := 0.15

# What is read from the street's material, once: the shader here has uniforms of the same names.
const SHARED: Array[StringName] = [
	&"jekyll_key", &"jekyll_wall", &"jekyll_ambient", &"jekyll_key_power", &"jekyll_wall_power",
	&"jekyll_flicker", &"jekyll_gutter",
	&"hyde_key", &"hyde_wall", &"hyde_ambient", &"hyde_key_power", &"hyde_wall_power",
	&"hyde_flicker", &"hyde_gutter",
	&"ink", &"flicker_speed", &"exposure", &"wash", &"grain", &"vignette", &"noise_tex",
]

## The street the name stands in.
@export var street: TitleBackground

var _zoom := 1.0 # how much larger than the screen the street draws its picture
var _slide := 0.0 # how far near things slide when the view leans, as a share of the picture
var _mouse_seen := false
## Where the sheet lies just now: `RECT`, unless it is being moved about (`--arrange`).
var rect := RECT:
	set(value):
		rect = value
		_set_param(&"bake_rect", Vector4(rect.position.x / 1920.0, rect.position.y / 1080.0,
				rect.size.x / 1920.0, rect.size.y / 1080.0))
		queue_redraw()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if material:
		material = material.duplicate()
	if street:
		for param in SHARED:
			_set_param(param, _street_param(param))
		_slide = float(_street_param(&"parallax_depth"))
		_zoom = 1.0 / (1.0 - _slide * 2.5)
	rect = RECT
	resized.connect(queue_redraw)
	_follow()
	# Every frame, after the tweens have moved the street: reading it in _process would be a
	# frame late.
	RenderingServer.frame_pre_draw.connect(_follow)
	if Shot.has_arg("arrange"):
		get_parent().add_child.call_deferred(TitleArrange.new(self)) # over everything, the menu too


## Where a place on the street's baked picture (in its 1920 x 1080 pixels) is on this control.
func on_screen(at: Vector2) -> Vector2:
	return (at / Vector2(1920.0, 1080.0) - Vector2(0.5, 0.5)) * _picture_size() + size * 0.5


func _draw() -> void:
	var sheet := (material as ShaderMaterial).get_shader_parameter(&"sheet") as Texture2D
	if sheet:
		var corner := on_screen(rect.position)
		draw_texture_rect(sheet, Rect2(corner, on_screen(rect.end) - corner), false)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse_seen = true




# Takes the street's face, lamps and dark, and leans with it.
func _follow() -> void:
	if not street:
		return
	_set_param(&"shift", street.shift)
	_set_param(&"lamps", street.lamps)
	_set_param(&"blackout", street.darkness)
	var lean := Vector2.ZERO
	if street.parallax > 0.0 and _mouse_seen and size.x > 0.0:
		var m := (get_local_mouse_position() / size - Vector2(0.5, 0.5)) * 2.0
		lean = m.clamp(-Vector2.ONE, Vector2.ONE) * street.parallax
	_set_param(&"slide", -lean * (1.0 - HAZE) * _slide * _picture_size())


# The size the street's whole baked picture has on the screen: it covers the screen, cropped at
# the sides or at top and bottom, and is drawn a little larger for room to lean.
func _picture_size() -> Vector2:
	var aspect := size.x / maxf(size.y, 1.0)
	var fit := Vector2.ONE
	if aspect > TitleBackground.BAKE_ASPECT:
		fit.y = TitleBackground.BAKE_ASPECT / aspect
	else:
		fit.x = aspect / TitleBackground.BAKE_ASPECT
	return size / fit * _zoom


# A parameter of the street's material, or the shader's own value where the material leaves it.
func _street_param(param: StringName) -> Variant:
	var mat := street.material as ShaderMaterial
	if not mat:
		return null
	var value: Variant = mat.get_shader_parameter(param)
	if value == null:
		value = RenderingServer.shader_get_parameter_default(mat.shader.get_rid(), param)
	return value


func _set_param(param: StringName, value: Variant) -> void:
	var mat := material as ShaderMaterial
	if mat and value != null:
		mat.set_shader_parameter(param, value)
