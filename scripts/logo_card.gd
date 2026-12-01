extends ColorRect
## The logo as a screen of its own: a card with the game's initial on it, cut across by one
## stroke, lit by Jekyll's lamp above the stroke and Hyde's below it. Nothing leads to it; run
## scenes/logo_card.tscn. The game shows a still of it while it starts (`--splash`, below).
## shaders/logo_card.gdshader draws all of it, from the sheet studio/logo_bake.gd bakes from
## the drawing.
##
## `--size=1080x1920` (or any other) shows it in a window of that size; with `--shot` that is
## also the size of the picture saved. `--splash` shows it as the picture shown while the
## game starts, art/logo/splash.png, which is a shot of that, 1280 by 720:
##
##   tools/shot.sh /abs/splash.png res://scenes/logo_card.tscn --splash --size=1280x720
##
## There the card is small, the grain is left out (it would only make the file large) and the
## edges fade into the colour of the page the picture sits on while the game loads
## (`boot_splash/bg_color` in project.godot).
##
## `--icon` shows the game's icon, art/logo/icon.png, which is a shot of that, 512 pixels square
## (`--icon --size=512x512`): the letter large on the card's stock, which fills the square,
## with its star and the stroke and without the card's outline. It is drawn plainly, with no
## pencil strokes, wash or grain, to stay clear when it is very small.

# Where studio/logo_bake.gd found the stroke's two ends and the star on the sheet, and how far
# the star reaches from its middle (a little more than the bake says, to take in its points).
const STROKE_TOP := Vector2(0.6771, 0.0833)
const STROKE_BOTTOM := Vector2(0.3333, 0.8932)
const STAR_AT := Vector2(0.4993, 0.4993)
const STAR_REACH := 0.075
## How large the drawing's sheet is in the starting picture: the card is a little under a
## quarter of the picture's height.
const SPLASH_SIZE := 0.415
## The colour the starting picture's edges fade into: the sky's own, about. project.godot's
## `boot_splash/bg_color` is the same.
const SPLASH_EDGE := Color(0.105, 0.09, 0.31)
## In the icon: how large the sheet is, for the letter to fill most of the square, and the
## place on the sheet that is in the middle, the middle of the letter.
const ICON_SIZE := 2.3
const ICON_CENTRE := Vector2(0.49, 0.508)
# The title street's lamps (shaders/title_material.tres over shaders/background.gdshader): the
# lamp post, the wall lanterns and the unlit air. The lamps and the letter here are in the same.
const LAMP_JEKYLL := Color(0.03, 0.95, 0.92)
const LAMP_HYDE := Color(1.0, 0.12, 0.72)
const AIR := Color(0.15, 0.18, 0.55)


func _ready() -> void:
	var look := material as ShaderMaterial
	for colour: Array in [["line_colour", Palette.OUTLINE], ["hot", Palette.HOT],
			["jekyll", LAMP_JEKYLL], ["jekyll_deep", Palette.JEKYLL_DEEP],
			["hyde", LAMP_HYDE], ["hyde_deep", Palette.HYDE_DEEP], ["ambient", AIR],
			["jekyll_stock_light", Palette.J_STOCK_LIGHT], ["jekyll_stock", Palette.J_STOCK],
			["hyde_stock_light", Palette.H_STOCK_LIGHT], ["hyde_stock", Palette.H_STOCK],
			["stain_body", Palette.INK_BODY], ["stain_bloom", Palette.INK_BLOOM]]:
		look.set_shader_parameter(colour[0], colour[1])
	look.set_shader_parameter("stroke_top", STROKE_TOP)
	look.set_shader_parameter("stroke_bottom", STROKE_BOTTOM)
	look.set_shader_parameter("star_at", STAR_AT)
	look.set_shader_parameter("star_reach", STAR_REACH)
	if Shot.has_arg("splash"):
		look.set_shader_parameter("size", SPLASH_SIZE)
		look.set_shader_parameter("grain", 0.0)
		look.set_shader_parameter("edge_fade", 1.0)
		look.set_shader_parameter("edge_colour", SPLASH_EDGE)
	if Shot.has_arg("icon"):
		look.set_shader_parameter("icon", 1.0)
		look.set_shader_parameter("size", ICON_SIZE)
		look.set_shader_parameter("centre", ICON_CENTRE)
		for plain: String in ["grain", "wash", "vignette", "stock_hatch", "hatch", "mist"]:
			look.set_shader_parameter(plain, 0.0)
	resized.connect(_fit)
	_fit()
	var asked := Shot.arg("size").split("x")
	if not Shot.has_arg("shot") and asked.size() == 2 and int(asked[0]) > 0 and int(asked[1]) > 0:
		var window := get_window()
		window.mode = Window.MODE_WINDOWED
		window.size = Vector2i(int(asked[0]), int(asked[1]))
	Shot.run_if_requested(self)


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_tree().quit()


func _fit() -> void:
	(material as ShaderMaterial).set_shader_parameter("rect_size", size)
