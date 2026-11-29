class_name ArenaTabs
extends Control
## The help's slip on the arena's right edge, under the place ArenaLayout.tab_right keeps: a
## small slip of night stock that sticks in from outside the border, with a "?" on it, that
## opens the help book. It only shows its mark and says where it is: ArenaViews answers the
## pointer.

## Border width at rest and lit: a lit tab is raised, with a brighter, heavier edge.
const EDGE := 1.5
const EDGE_LIT := 2.0
## The help's slip: its mark, the mark's size, its height, and its distance under the tab.
const HELP := "?"
const HELP_SIZE := 20
const HELP_HEIGHT := 36.0
const HELP_GAP := 8.0

## "help" while the pointer is on the slip, "" otherwise: it is then drawn lit.
var lit := "":
	set(value):
		if value != lit:
			lit = value
			queue_redraw()

var _font := FontVariation.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_font.base_font = ThemeDB.fallback_font
	_font.variation_embolden = 0.6
	_font.spacing_glyph = 1


func _ready() -> void:
	resized.connect(queue_redraw)


## Where the help's slip lies, in this element's own coordinates.
func help_rect() -> Rect2:
	var tab := ArenaLayout.tab_right(size)
	return Rect2(tab.position.x, tab.end.y + HELP_GAP, tab.size.x, HELP_HEIGHT)


## "help" when the slip holds `point`, "" otherwise.
func tab_at(point: Vector2) -> String:
	if help_rect().has_point(point):
		return "help"
	return ""


func _draw() -> void:
	_draw_slip()
	var mark := _font.get_string_size(HELP, HORIZONTAL_ALIGNMENT_LEFT, -1.0, HELP_SIZE)
	var middle := help_rect().get_center()
	draw_string(_font, middle + Vector2(-mark.x * 0.5, _font.get_ascent(HELP_SIZE) - mark.y * 0.5), HELP,
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, HELP_SIZE, Palette.CHALK if lit == "help" else Palette.CHALK_2)


# The slip: a square slip whose outer side runs off the page.
func _draw_slip() -> void:
	var r := help_rect()
	var inner := r.position.x
	var outer := r.end.x + 4.0
	var slip := PackedVector2Array([Vector2(outer, r.position.y), Vector2(inner, r.position.y),
			Vector2(inner, r.end.y), Vector2(outer, r.end.y)])
	var is_lit := lit == "help"
	draw_colored_polygon(slip, Palette.NIGHT_3 if is_lit else Palette.NIGHT_2)
	draw_polyline(slip, Palette.CHALK if is_lit else Palette.RULE, EDGE_LIT if is_lit else EDGE)
