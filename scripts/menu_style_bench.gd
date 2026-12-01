extends Control
## Shows each of the menus' marks and text styles over the title's street, to check them in
## a still: `tools/shot.sh /abs/style.png res://scenes/menu_style_bench.tscn [args]`.
##
## - (no argument): a plate at rest and chosen, a veil with a heading, rows, settings and a
##   hint, two tags, and the bare marks with their names.
## - `--zoom=3`: everything drawn that many times larger, about the top-left corner, to see
##   the diamond's six lines and the rule's ends.
## - `--plain`: the street alone, to see what lies under each sample.

const PLATE_LABELS := ["Begin", "Resume"]

@onready var _marks: Control = $Marks


func _ready() -> void:
	_marks.visible = not Shot.has_arg("plain")
	var zoom := float(Shot.arg("zoom")) if Shot.has_arg("zoom") else 1.0
	_marks.scale = Vector2(zoom, zoom)
	_marks.draw.connect(_draw_marks)
	Shot.run_if_requested(self)


func _draw_marks() -> void:
	var c := _marks
	# Two plates, at rest and chosen, on the left.
	_plate(c, Vector2(250.0, 92.0), PLATE_LABELS[0], false)
	_plate(c, Vector2(250.0, 196.0), PLATE_LABELS[1], true)

	# A veil with a heading, rows and settings, in the middle of the street.
	var veil := Rect2(420.0, 40.0, 360.0, 470.0)
	MenuStyle.draw_band(c, veil, MenuStyle.VEIL, veil.size.x * 0.2, 26.0)
	var mid := veil.get_center().x
	var y := veil.position.y + 30.0 + 14.0
	MenuStyle.draw_label(c, Vector2(mid, y), "Settings", MenuStyle.Style.HEADING, Palette.CHALK)
	y += 26.0
	MenuStyle.draw_quiet_rule(c, Vector2(mid - 120.0, y), Vector2(mid + 120.0, y))
	MenuStyle.draw_diamond(c, Vector2(mid, y), Palette.CHALK_3)
	y += 34.0
	MenuStyle.draw_label(c, Vector2(mid, y), "How to play", MenuStyle.Style.ROW, Palette.CHALK_2)
	y += 44.0
	var chosen := "Settings"
	var half := MenuStyle.width(MenuStyle.Style.ROW, chosen) * 0.5
	MenuStyle.draw_label(c, Vector2(mid, y), chosen, MenuStyle.Style.ROW, Palette.HOT)
	MenuStyle.draw_diamond(c, Vector2(mid - half - 14.0 - 7.0, y), Palette.JEKYLL)
	MenuStyle.draw_diamond(c, Vector2(mid + half + 14.0 + 7.0, y), Palette.HYDE)
	y += 44.0
	MenuStyle.draw_label(c, Vector2(mid, y), "Quit game", MenuStyle.Style.ROW, Palette.CHALK_3)
	y += 48.0
	var left := veil.position.x + 48.0
	var right := veil.end.x - 48.0
	_setting(c, left, right, y, "Reduce flashes", true)
	y += 40.0
	_setting(c, left, right, y, "Story at night", false)
	y += 40.0
	MenuStyle.draw_label(c, Vector2(left + 22.0, y), "Music", MenuStyle.Style.NAME, Palette.CHALK_2,
			HORIZONTAL_ALIGNMENT_LEFT)
	MenuStyle.draw_label(c, Vector2(right, y), "80", MenuStyle.Style.NUMBER, Palette.CHALK,
			HORIZONTAL_ALIGNMENT_RIGHT)
	MenuStyle.draw_label(c, Vector2(right - MenuStyle.width(MenuStyle.Style.NUMBER, "80") - 6.0, y),
			"at", MenuStyle.Style.VALUE, Palette.CHALK_2, HORIZONTAL_ALIGNMENT_RIGHT)
	y += 52.0
	MenuStyle.draw_label(c, Vector2(mid, y), "Up and Down to choose, Enter to take", MenuStyle.Style.HINT,
			Palette.CHALK_2)

	# Two tags in the top-right corner: at rest, and chosen.
	var settings_w := _tag_width("Settings")
	_tag(c, Vector2(1152.0 - 12.0 - settings_w, 12.0), "Settings", true)
	_tag(c, Vector2(1152.0 - 12.0 - settings_w - 10.0 - _tag_width("Help"), 12.0), "Help", false)

	# The bare marks, named, on the right.
	var at := Vector2(860.0, 90.0)
	MenuStyle.draw_band(c, Rect2(at.x - 30.0, at.y - 30.0, 300.0, 300.0), MenuStyle.VEIL_DEEP, 40.0, 26.0)
	_named(c, at, "Rule")
	MenuStyle.draw_rule(c, at + Vector2(80.0, 0.0), at + Vector2(230.0, 0.0))
	at.y += 40.0
	_named(c, at, "Quiet rule")
	MenuStyle.draw_quiet_rule(c, at + Vector2(80.0, 0.0), at + Vector2(230.0, 0.0))
	at.y += 40.0
	_named(c, at, "Diamond")
	MenuStyle.draw_diamond(c, at + Vector2(100.0, 0.0), Palette.JEKYLL)
	MenuStyle.draw_diamond(c, at + Vector2(130.0, 0.0), Palette.HYDE)
	MenuStyle.draw_diamond(c, at + Vector2(160.0, 0.0), Palette.CHALK_3)
	at.y += 40.0
	_named(c, at, "Bare")
	MenuStyle.draw_bare_diamond(c, at + Vector2(100.0, 0.0))
	at.y += 40.0
	_named(c, at, "Band")
	MenuStyle.draw_band(c, Rect2(at + Vector2(80.0, -16.0), Vector2(150.0, 32.0)), Palette.INK_BODY, 40.0, 8.0)
	at.y += 40.0
	_named(c, at, "Scrim")
	c.draw_rect(Rect2(at + Vector2(80.0, -12.0), Vector2(150.0, 24.0)), MenuStyle.SCRIM)

	# Over the lit brick wall on the right: a row on veil, to judge the contrast.
	var wall := Rect2(800.0, 340.0, 320.0, 130.0)
	MenuStyle.draw_band(c, wall, MenuStyle.VEIL, wall.size.x * 0.2, 26.0)
	MenuStyle.draw_label(c, wall.get_center() + Vector2(0.0, -14.0), "Back to the street", MenuStyle.Style.ROW,
			Palette.CHALK_2)
	MenuStyle.draw_label(c, wall.get_center() + Vector2(0.0, 18.0), "A hint in small italic", MenuStyle.Style.HINT,
			Palette.CHALK_2)


## A plate drawn from the marks alone, to see them together: its band, two rules, two
## diamonds and two tails. (The plate as a control is its own script.)
func _plate(c: CanvasItem, centre: Vector2, words: String, chosen: bool) -> void:
	const W := 260.0
	const H := 48.0
	var box := Rect2(centre - Vector2(W, H) * 0.5, Vector2(W, H))
	MenuStyle.draw_band(c, box.grow_individual(52.0, 8.0, 52.0, 8.0),
			MenuStyle.VEIL_DEEP if chosen else MenuStyle.VEIL, 52.0, 8.0)
	MenuStyle.draw_rule(c, box.position, Vector2(box.end.x, box.position.y))
	MenuStyle.draw_rule(c, Vector2(box.position.x, box.end.y), box.end)
	var half := MenuStyle.width(MenuStyle.Style.PLATE, words) * 0.5
	var d := half + 12.0 + MenuStyle.DIAMOND_SIZE * 0.5
	MenuStyle.draw_diamond(c, centre - Vector2(d, 0.0), Palette.JEKYLL if chosen else Palette.CHALK_3)
	MenuStyle.draw_diamond(c, centre + Vector2(d, 0.0), Palette.HYDE if chosen else Palette.CHALK_3)
	var reach := 52.0 if chosen else 26.0
	var tail := d + MenuStyle.DIAMOND_SIZE * 0.5 + 6.0
	c.draw_line(centre - Vector2(tail, 0.0), Vector2(box.position.x - reach, centre.y), Palette.JEKYLL,
			MenuStyle.RULE_WIDTH, true)
	c.draw_line(centre + Vector2(tail, 0.0), Vector2(box.end.x + reach, centre.y), Palette.HYDE,
			MenuStyle.RULE_WIDTH, true)
	MenuStyle.draw_label(c, centre, words, MenuStyle.Style.PLATE, Palette.HOT if chosen else Palette.CHALK)


## A settings row: a switch on (JEKYLL diamond, On) or off (bare stroke, Off).
func _setting(c: CanvasItem, left: float, right: float, y: float, name_words: String, on: bool) -> void:
	MenuStyle.draw_label(c, Vector2(left + 22.0, y), name_words, MenuStyle.Style.NAME, Palette.CHALK_2,
			HORIZONTAL_ALIGNMENT_LEFT)
	var word := "On" if on else "Off"
	var w := MenuStyle.width(MenuStyle.Style.VALUE, word)
	MenuStyle.draw_label(c, Vector2(right, y), word, MenuStyle.Style.VALUE, Palette.CHALK if on else Palette.CHALK_2,
			HORIZONTAL_ALIGNMENT_RIGHT)
	var mark := Vector2(right - w - 8.0 - MenuStyle.DIAMOND_SIZE * 0.5, y)
	if on:
		MenuStyle.draw_diamond(c, mark, Palette.JEKYLL)
	else:
		MenuStyle.draw_bare_diamond(c, mark)


## A tag: its word on a patch of veil with a rule under it; quiet at rest, the rule when chosen.
func _tag(c: CanvasItem, top_left: Vector2, words: String, chosen: bool) -> void:
	var box := Rect2(top_left, Vector2(_tag_width(words), 36.0))
	c.draw_rect(box, MenuStyle.VEIL)
	var mid := box.get_center()
	MenuStyle.draw_label(c, mid - Vector2(0.0, 2.0), words, MenuStyle.Style.TAG, Palette.HOT if chosen else Palette.CHALK_2)
	var under := Vector2(box.position.x + 12.0, box.end.y - 8.0)
	var end := Vector2(box.end.x - 12.0, under.y)
	if chosen:
		MenuStyle.draw_rule(c, under, end)
	else:
		MenuStyle.draw_quiet_rule(c, under, end)


func _tag_width(words: String) -> float:
	return MenuStyle.width(MenuStyle.Style.TAG, words) + 24.0


func _named(c: CanvasItem, at: Vector2, words: String) -> void:
	MenuStyle.draw_label(c, at, words, MenuStyle.Style.HINT, Palette.CHALK_2, HORIZONTAL_ALIGNMENT_LEFT)
