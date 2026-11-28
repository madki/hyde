class_name ArenaRestraint
extends Control
## The restraint gauge on the arena's page: the word RESTRAINT at the top left, and under it a
## track of numbered steps, from 1 at the gauge's left edge to the limit at the right, with tick
## marks along both its sides. A lower limit is a shorter track from the same start. Under each
## number lies a round pip, each touching the next (shaders/arena_restraint_strip.gdshader):
## an unspent pip is raised night with a plain chalk ring. Hyde's ink lies over every step that
## has been reached, and a spent pip is filled with the deepest ink under a dashed ring in his
## light, so the amount of ink is the reading, and a clean track reads nothing. The last
## step is marked as Hyde's. One step short of it the ink looks threatening (see
## shaders/arena_restraint.gdshader).
##
## The gauge works out no rule. Give it what RulesView.table() returns with `show_table`: it
## shows that table's meter against that table's limit.
##
## The tight twist (`show_tight`): before the scene, the steps the scene will take from the
## track have dashed rings in the twist's colour; in the scene, the shorter track ends at a
## tick in that colour with the number taken, "−2". `twist_acted` is sent as the scene's
## shorter limit is first shown.

## The tight twist's lower limit is shown in the scene.
signal twist_acted

const INK_SHADER: Shader = preload("res://shaders/arena_restraint.gdshader")
const STRIP_SHADER: Shader = preload("res://shaders/arena_restraint_strip.gdshader")
const LINE_MATERIAL: ShaderMaterial = preload("res://shaders/pencil_line_material.tres")

## Distance from one step to the next, in pixels, where the gauge is wide enough for it.
const PITCH := 34.0
## Half the track's height, and how far its middle lies above the gauge's foot.
const TRACK_HALF := 19.0
const TRACK_FROM_FOOT := 28.0
## The size of the word over the track, and its baseline under the gauge's top.
const WORD_SIZE := 14
const WORD_BASE := 13.0
## His mark stands over the last step when the track has at least this many; on a shorter
## track it would lie on the word, and is written after the track's end, this far from it.
const MARK_OVER_FROM := 4
const MARK_GAP := 8.0
## In the tight scene the track ends at a tick: his mark keeps this far from it.
const TIGHT_CLEAR := 9.0
## Tick marks to a step, and the lengths of a short one and of the one at a step's middle.
const TICKS := 4
const TICK_SHORT := 4.5
const TICK_LONG := 9.0
## Room around the gauge that the ink may be thrown into, in pixels.
const SPILL := 30.0
## The strip under the numbers: the usual radius of the patch under each number, half the
## pitch so that each touches the next.
const BEAD := 17.0
## Seconds the ink takes to cover a step, and to turn threatening or calm again.
const INK_TIME := 0.6
const THREAT_TIME := 1.2
## The most one frame moves the ink's clock, in seconds: a long frame (a hidden browser tab
## coming back) does not make the ink jump.
const MAX_FRAME := 0.1

## The tremble before a breakout: how far the last step and his mark are thrown at its
## strongest, in pixels, how often they are thrown anew, and how much larger his mark grows.
const TREMBLE_REACH := 3.5
const TREMBLE_EVERY := 1.0 / 30.0
const TREMBLE_GROWTH := 0.3

## A pip's ring: its width, and how many dashes a spent pip's ring is broken into.
const RING := 1.5
const DASHES := 10

## Changes the lines and the blots a little while keeping the look.
@export var rng_seed := 5

## What is shown: the meter, and the limit it is read against.
var meter := 0
var limit := 5

var _marks := Control.new()
var _strip := Control.new()
var _ink := ColorRect.new()
var _text := Control.new()
var _ink_material := ShaderMaterial.new()
var _strip_material := ShaderMaterial.new()
var _heavy := FontVariation.new()
var _slanted := FontVariation.new()
var _change: Tween
## How many steps are inked, and how threatening the ink looks (0 to 1): both eased.
var _level := 0.0:
	set(value):
		_level = value
		_text.queue_redraw()
		_ink_material.set_shader_parameter("level", value)
var _threat := 0.0:
	set(value):
		_threat = value
		_ink_material.set_shader_parameter("threat", value)
		set_process(value > 0.0 or tremble > 0.0)
var _clock := 0.0
## How hard the track's last step and his mark tremble, 0 (still) to 1: see `tremble_over`.
var tremble := 0.0:
	set(value):
		tremble = clampf(value, 0.0, 1.0)
		if tremble <= 0.0:
			_thrown = Vector2.ZERO
		set_process(_threat > 0.0 or tremble > 0.0)
		_text.queue_redraw()
## Where the tremble has thrown them now, and how long ago.
var _thrown := Vector2.ZERO
var _thrown_for := 0.0
var _tremble_tween: Tween
## The lock of a play that adds no restraint: how present it is, and how far it has fallen.
var _lock := 0.0:
	set(value):
		_lock = value
		_text.queue_redraw()
var _lock_fall := 0.0:
	set(value):
		_lock_fall = value
		_text.queue_redraw()
var _lock_move: Tween
## The still mark of what the chosen play would do: "" for none, "step" (the next step is
## outlined: it adds restraint), "breakout" (the outline is on the HYDE! end: he breaks out)
## or "lock" (it adds none).
## The tight twist: how many steps the scene takes from the track (0 for none), and whether
## this is the scene.
var tight_drop := 0
var tight_scene := false
var ghost := "":
	set(value):
		ghost = value
		_text.queue_redraw()


func _init() -> void:
	# The engine's own font, as on the cards, until the game has its two faces.
	_heavy.base_font = ThemeDB.fallback_font
	_heavy.variation_embolden = 0.9
	_heavy.spacing_glyph = 1
	_slanted.base_font = ThemeDB.fallback_font
	_slanted.variation_embolden = 0.5
	_slanted.variation_transform = Transform2D(Vector2(1.0, 0.22), Vector2(0.0, 1.0), Vector2.ZERO)

	_marks.material = LINE_MATERIAL
	_marks.draw.connect(_draw_marks)
	_strip_material.shader = STRIP_SHADER
	_strip.material = _strip_material
	_strip.draw.connect(_draw_strip)
	_ink_material.shader = INK_SHADER
	_ink.material = _ink_material
	_text.draw.connect(_draw_text)
	# The ink lies over the marks and the strip, and the numbers are read through it.
	for child: Control in [_marks, _strip, _ink, _text]:
		child.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(child)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)


func _ready() -> void:
	resized.connect(_lay_out)
	_lay_out()


func _process(delta: float) -> void:
	_clock += minf(delta, MAX_FRAME)
	_ink_material.set_shader_parameter("clock", _clock)
	if tremble > 0.0:
		_thrown_for += delta
		if _thrown_for >= TREMBLE_EVERY:
			_thrown_for = 0.0
			_thrown = Vector2.from_angle(randf() * TAU) * TREMBLE_REACH * tremble * randf_range(0.5, 1.0)
			_text.queue_redraw()


## Shows the restraint of a table, as RulesView.table() gives it.
func show_table(table: Dictionary) -> void:
	var restraint: Dictionary = table.restraint
	show_meter(restraint.meter, restraint.limit)


## The tight twist: `drop` steps taken from the track in the scene (0 for none), and whether
## the scene is the round now.
func show_tight(drop: int, scene: bool) -> void:
	if drop == tight_drop and scene == tight_scene:
		return
	var acts := drop > 0 and scene and not tight_scene
	tight_drop = drop
	tight_scene = scene
	_text.queue_redraw()
	if acts:
		twist_acted.emit()


## Shows `new_meter` on a track that ends at `new_limit`: the ink comes over the steps, or
## draws back from them, in its own time.
func show_meter(new_meter: int, new_limit: int) -> void:
	if new_limit < limit and tight_drop > 0 and tight_scene:
		twist_acted.emit()
	if new_limit != limit:
		limit = maxi(new_limit, 1)
		_lay_out()
	meter = clampi(new_meter, 0, limit)
	# The nearer the end of the track, the nearer the dread in the music.
	Music.set_dread("restraint", (meter - 2.0) / maxf(limit - 2.0, 1.0))
	if _change:
		_change.kill()
	_change = create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_change.tween_property(self, "_level", float(meter), INK_TIME)
	_change.tween_property(self, "_threat", _threat_of(), THREAT_TIME)


## A small lock on the next step of the track: the play adds no restraint. With `on` it
## lands there; without, it opens and falls away. Returns the tween doing it.
func set_lock(on: bool) -> Tween:
	if _lock_move:
		_lock_move.kill()
	_lock_move = create_tween()
	if on:
		_lock_fall = -1.0
		_lock_move.tween_property(self, "_lock", 1.0, 0.12)
		_lock_move.parallel().tween_property(self, "_lock_fall", 0.0, 0.2).set_ease(Tween.EASE_IN)
	else:
		_lock_move.tween_property(self, "_lock_fall", 1.0, 0.35).set_ease(Tween.EASE_IN)
		_lock_move.parallel().tween_property(self, "_lock", 0.0, 0.35).set_ease(Tween.EASE_IN)
	return _lock_move


## The middle of the track's last step, the HYDE! end, on the page.
func end_place() -> Vector2:
	return get_global_transform() * _step(limit)


## The track's last step and his mark begin to tremble, harder and harder over `seconds`:
## he is about to break out. They go on until `tremble` is set to 0. Returns the tween doing
## it, for the beat queue to keep at its rate. The caller leaves it out with "reduce flashes" on.
func tremble_over(seconds: float) -> Tween:
	if _tremble_tween:
		_tremble_tween.kill()
	tremble = 0.0
	_tremble_tween = create_tween()
	_tremble_tween.tween_property(self, "tremble", 1.0, seconds).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	return _tremble_tween


## The tremble stops at once.
func still() -> void:
	if _tremble_tween:
		_tremble_tween.kill()
	tremble = 0.0


## Puts the ink where it belongs at once, without the change there.
func snap() -> void:
	still()
	if _lock_move:
		_lock_move.kill()
	_lock = 0.0
	if _change:
		_change.kill()
	_level = float(meter)
	_threat = _threat_of()


## The ink is threatening while the meter stands one step short of the track's end.
func _threat_of() -> float:
	return 1.0 if meter > 0 and meter == limit - 1 else 0.0


func _pitch() -> float:
	return minf(PITCH, size.x / limit)


## The height of the track's middle.
func _track_y() -> float:
	return size.y - TRACK_FROM_FOOT


## The middle of the i-th step, 1 to `limit`: the track begins at the gauge's left edge.
func _step(i: int) -> Vector2:
	return Vector2((i - 0.5) * _pitch(), _track_y())


func _lay_out() -> void:
	var spill := Vector2(SPILL, SPILL)
	_ink.position = -spill
	_ink.size = size + spill * 2.0
	for child: Control in [_marks, _strip, _text]:
		child.size = size
	_ink_material.set_shader_parameter("first", _step(1) + spill)
	_ink_material.set_shader_parameter("pitch", _pitch())
	_ink_material.set_shader_parameter("rect_size", _ink.size)
	_ink_material.set_shader_parameter("seed", float(rng_seed))
	_strip_material.set_shader_parameter("first", _step(1))
	_strip_material.set_shader_parameter("pitch", _pitch())
	_strip_material.set_shader_parameter("steps", float(limit))
	_strip_material.set_shader_parameter("radius", minf(BEAD, _pitch() * 0.5))
	_strip_material.set_shader_parameter("seed", float(rng_seed))
	_strip_material.set_shader_parameter("paper", Palette.NIGHT_3)
	for child: Control in [_marks, _strip, _text]:
		child.queue_redraw()


## The tick marks along both sides of the track.
func _draw_marks() -> void:
	var pencil := Pencil.new(rng_seed)
	pencil.colour = Palette.RULE
	var left := _step(1).x - _pitch() * 0.5
	var count := limit * TICKS
	for side: float in [-1.0, 1.0]:
		for k in count:
			var x := left + (k + 0.5) * _pitch() / TICKS + pencil.randf_range(-0.5, 0.5)
			# The mark at a step's middle is the long one.
			var long := k % TICKS == TICKS / 2
			var length := (TICK_LONG if long else TICK_SHORT) + pencil.randf_range(-0.8, 0.8)
			var from := Vector2(x, _track_y() + side * TRACK_HALF)
			var to := from + Vector2(pencil.randf_range(-0.6, 0.6), side * length)
			pencil.stroke(PackedVector2Array([from, to]), 2.3 if long else 1.7, 0.3, 0.0)
	pencil.draw(_marks)


## The strip under the numbers is drawn by its shader: this gives it the gauge to draw over.
func _draw_strip() -> void:
	_strip.draw_rect(Rect2(Vector2.ZERO, size), Color.WHITE)


## The word, the numbers, and whose the end of the track is.
func _draw_text() -> void:
	var word_at := Vector2(0.0, WORD_BASE)
	var word := Text.say("hover.restraint.word")
	# Chalk with a dark edge: the word lies on the page itself, slate or ink.
	_text.draw_string_outline(_heavy, word_at, word, HORIZONTAL_ALIGNMENT_LEFT, -1.0, WORD_SIZE, 4, Color(Palette.OUTLINE, 0.7))
	_text.draw_string(_heavy, word_at, word, HORIZONTAL_ALIGNMENT_LEFT, -1.0, WORD_SIZE, Palette.CHALK_2)
	var number_size := 17
	var drop := (_heavy.get_ascent(number_size) - _heavy.get_descent(number_size)) * 0.5
	# An unspent pip keeps the strip's raised night under a plain ring; a spent one is filled
	# with the deepest ink under a dashed ring in Hyde's light. The number is chalk on both.
	var pip := minf(BEAD, _pitch() * 0.5) - RING
	for i in range(1, limit + 1):
		var at := _step(i)
		if i == limit:
			at += _thrown
		if _level >= i - 0.5:
			_text.draw_circle(at, pip, Palette.INK_DEEP)
			_draw_dashed_ring(at, pip, Palette.HYDE)
		elif tight_drop > 0 and not tight_scene and i > limit - tight_drop:
			# A step the tight scene will take from the track.
			_draw_dashed_ring(at, pip, Palette.TWIST)
		else:
			_text.draw_arc(at, pip, 0.0, TAU, 32, Palette.CHALK_2, RING, true)
		_text.draw_string(_heavy, Vector2(at.x - _pitch() * 0.5, at.y + drop), str(i), HORIZONTAL_ALIGNMENT_CENTER,
				_pitch(), number_size, Palette.CHALK)
	# Written by hand above the last step, slanting up and away from it; after a short
	# track's end, level with its numbers.
	var whose := Text.say("hover.restraint.mark")
	var width := _slanted.get_string_size(whose, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 12).x
	var tight := tight_drop > 0 and tight_scene
	var track_end := _pitch() * limit
	# Trembling, his mark is thrown the other way from the step, grows, and takes his light.
	var grown := Vector2.ONE * (1.0 + TREMBLE_GROWTH * tremble)
	if limit >= MARK_OVER_FROM:
		var mark_x := _step(limit).x - width * 0.5 + 6.0
		if tight:
			# The mark ends short of the tick, not across its top.
			mark_x = minf(mark_x, track_end - TIGHT_CLEAR - width)
		_text.draw_set_transform(Vector2(mark_x, _track_y() - TRACK_HALF - TICK_LONG + 2.0) - _thrown,
				deg_to_rad(-9.0), grown)
	else:
		var mark_drop := (_slanted.get_ascent(12) - _slanted.get_descent(12)) * 0.5
		var gap := MARK_GAP + (TIGHT_CLEAR if tight else 0.0)
		_text.draw_set_transform(Vector2(track_end + gap, _track_y() + mark_drop) - _thrown, 0.0, grown)
	_text.draw_string_outline(_slanted, Vector2.ZERO, whose, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 12, 4, Color(Palette.OUTLINE, 0.7))
	_text.draw_string(_slanted, Vector2.ZERO, whose, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 12,
			Palette.CHALK_2.lerp(Palette.HYDE, tremble))
	_text.draw_set_transform(Vector2.ZERO, 0.0)
	if tight:
		# The tight scene's track ends short: a tick in the twist's colour, and what it took.
		var end := _step(limit).x + _pitch() * 0.5
		_text.draw_line(Vector2(end, _track_y() - TRACK_HALF - 4.0), Vector2(end, _track_y() + TRACK_HALF + 4.0),
				Palette.TWIST, 2.0)
		_text.draw_string(_heavy, Vector2(end + 3.0, _track_y() + TRACK_HALF + 12.0), "−%d" % tight_drop,
				HORIZONTAL_ALIGNMENT_LEFT, -1.0, 10, Palette.TWIST)
	if _lock > 0.0:
		_draw_lock(_lock, _lock_fall)
	elif ghost == "lock":
		_draw_lock(0.7, 0.0)
	elif ghost == "step" or ghost == "breakout":
		var at := _step(limit if ghost == "breakout" else mini(meter + 1, limit))
		var heavy := ghost == "breakout"
		_text.draw_arc(at, minf(BEAD, _pitch() * 0.5) + (2.0 if heavy else 0.0), 0.0, TAU, 32,
				Color(Palette.HYDE, 0.95) if heavy else Color(Palette.CHALK, 0.85), 3.2 if heavy else 2.0)


## A ring broken into DASHES dashes, as on a spent pip.
func _draw_dashed_ring(at: Vector2, radius: float, colour: Color) -> void:
	var arc := TAU / DASHES
	for k in DASHES:
		var from := k * arc
		_text.draw_arc(at, radius, from, from + arc * 0.55, 6, colour, RING + 0.5, true)


# The lock: on a dark tag over the next step. Landing, it drops onto the step; opened, its
# shackle swings up and it falls away below the track.
func _draw_lock(alpha: float, fall: float) -> void:
	var _lock := alpha
	var _lock_fall := fall
	var at := _step(mini(meter + 1, limit)) + Vector2(0.0, 14.0 * _lock_fall if _lock_fall < 0.0 else 26.0 * _lock_fall)
	var ink := Color(Palette.CHALK, _lock)
	_text.draw_circle(at, 13.0, Color(Palette.NIGHT_2, _lock * 0.95))
	_text.draw_arc(at, 13.0, 0.0, TAU, 24, Color(Palette.RULE, _lock), 1.4)
	_text.draw_rect(Rect2(at + Vector2(-6.0, -1.0), Vector2(12.0, 9.0)), ink)
	# The shackle: shut while the lock holds, swung open as it falls.
	var open := clampf(_lock_fall, 0.0, 1.0)
	_text.draw_set_transform(at + Vector2(4.0, -1.0), -open * 1.1)
	_text.draw_arc(Vector2(-4.0, 0.0), 4.0, PI, TAU, 10, ink, 2.0)
	_text.draw_set_transform(Vector2.ZERO, 0.0)
