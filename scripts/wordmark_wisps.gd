class_name WordmarkWisps
extends Control
## Small curls of smoke that leak now and then from the top of the name's second d on the
## title street. A curl comes out of the point the way the point looks, winds round on itself,
## lets go of the point, drifts up a little and is gone. No two are alike, and the point is at
## rest as often as not.
##
## A child of the name (Wordmark), drawn behind it, in the lanterns' light as it falls on the
## name: Hyde's end of it. Dark when the street is.
## `--wisps=<seconds>` stops their clock at that moment, so a still of it comes out the same
## every time.

## The points: where each is on the name's sheet (x, y in 0..1 across and down it) and which
## way it looks (z, w; y down). Found from the letters' outline, studio/wordmark/name_cover.png:
## the places where little of a letter lies within reach.
const TIPS: Array[Vector4] = [
	Vector4(0.7244, 0.1224, 0.76, -0.65), # the top of the second d
]

# Lengths are in pixels of the sheet, so the curls keep their size next to the letters.
const OFTEN := 0.5 # how many of a point's turns bring a curl
# Seconds to a turn; a curl lives for one. Each point keeps its own time, from 0.8 to 1.3 of
# this, and the second d's comes out at the short end: 2.7 seconds.
const TURN_TIME := 3.4
const LENGTH := 58.0 # how long a curl's line is, at its longest
const WIND := 1.9 # how far round a curl winds, in half turns, at its most
const DRIFT := 12.0 # how far it climbs once it has let go
const CORE := 1.8 # how thick its line is
const HAZE := 6.0 # and the soft light round it
const STRENGTH := 0.9 # how bright it is at its brightest
const SEGMENTS := 18

var _wordmark: Wordmark
var _stopped_at := -1.0 # the moment the clock is held at, in seconds; running when below 0


func _init(wordmark: Wordmark) -> void:
	_wordmark = wordmark
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	show_behind_parent = true
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = add
	if Shot.has_arg("wisps"):
		_stopped_at = maxf(float(Shot.arg("wisps")), 0.0)


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var colour := _wordmark.lamp_light(true)
	if colour.get_luminance() < 0.005:
		return
	var unit := _wordmark.sheet_pixel()
	var t := _stopped_at if _stopped_at >= 0.0 else Time.get_ticks_msec() / 1000.0
	for i in TIPS.size():
		# Each point keeps its own time, cut into turns; what a turn brings is a matter of
		# chance, the same chance every time that turn is drawn.
		var turn_time := TURN_TIME * (0.8 + 0.5 * _chance(i, 0, 0))
		var clock := t / turn_time + _chance(i, 0, 1)
		var turn := int(clock)
		if _chance(i, turn, 2) > OFTEN:
			continue
		var age := clock - turn
		var tip := TIPS[i]
		var length := LENGTH * (0.5 + 0.5 * _chance(i, turn, 3)) * unit
		var wind := PI * WIND * (0.55 + 0.45 * _chance(i, turn, 4)) \
				* (1.0 if _chance(i, turn, 5) < 0.5 else -1.0)
		var heading := Vector2(tip.z, tip.w).angle() + (_chance(i, turn, 6) - 0.5) * 0.9
		var wobble := _chance(i, turn, 7) * TAU
		# It grows out of the point, then its tail lets go and follows its head.
		var head := 1.0 - pow(1.0 - minf(age * 1.8, 1.0), 2.0)
		var tail := smoothstep(0.45, 1.0, age) * 0.85
		var fade := smoothstep(0.0, 0.12, age) * (1.0 - smoothstep(0.55, 1.0, age))
		var lift := Vector2.UP * DRIFT * unit * age * age
		var at := _wordmark.on_sheet(Vector2(tip.x, tip.y))
		var path := PackedVector2Array()
		var core := PackedColorArray()
		var haze := PackedColorArray()
		for s in SEGMENTS + 1:
			var f := float(s) / SEGMENTS
			if f >= tail and f <= head:
				var along := (f - tail) / maxf(head - tail, 0.001)
				# Faint at both ends, so it neither starts nor stops at once.
				var a := STRENGTH * fade * smoothstep(0.0, 0.2, along) * (1.0 - along * along)
				path.append(at + lift)
				core.append(colour * a)
				haze.append(colour * (a * 0.3))
			# The way it goes turns faster the further along it is: that is the curl.
			var way := heading + wind * f * f + 0.35 * sin(f * 7.0 + wobble)
			at += Vector2.from_angle(way) * length / SEGMENTS
		if path.size() >= 2:
			draw_polyline_colors(path, haze, maxf(HAZE * unit, 2.0), true)
			draw_polyline_colors(path, core, maxf(CORE * unit, 1.0), true)


# A number from 0 to 1 that is always the same for the same point, turn and question.
static func _chance(point: int, turn: int, question: int) -> float:
	return fposmod(sin(point * 127.1 + turn * 311.7 + question * 74.7) * 43758.5453, 1.0)
