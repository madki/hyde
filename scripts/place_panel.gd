class_name PlacePanel
extends Control
## The list a screen offers to choose from (the title's menu, a sheet's rows), drawn by code
## with MenuStyle: no box and no border, only a veil, a dark ground that fades out at its
## sides and over its top and bottom. A heading (with the purse beside it) over its divider,
## an opening line, then rows to choose from under section headings, each with an optional
## price; the chosen one is lit (its words HOT, a diamond each side), and its second line of
## small writing stands under the rows. The first row marked as the way forward is drawn as
## the plate (MenuPlate) instead of a row.
##
##   panel.set_heading("The laboratory")
##   panel.set_purse(12, 2)
##   panel.lead = "The dawn brought two sovereigns."
##   panel.set_rows([
##       {text = "Begin", forward = true},
##       {section = "Cards"},
##       {text = "Night Walk", price = 4, detail = "Hyde: 2 Craving on the Cloak."},
##       {text = "Black tonic", price = 12, enabled = false, why = "Not enough sovereigns"},
##       {text = "Old Debt", sold = "sold"},
##       {text = "Leave"},
##   ])
##   panel.row_chosen.connect(_on_row_chosen)
##   panel.back.connect(_on_back)
##
## A row is a Dictionary; every key but `text` may be left out:
## - `text: String`: the row's words (set in capitals).
## - `forward: bool` (false): the way on from this list (Begin): the first such row is drawn
##   as the plate, a little apart from the rows. It is chosen and taken as any row is.
## - `price: int`: shown in gold at the right, with a coin; 0 is written "free"; left out (or
##   below 0) there is no price. A list with prices has its words at the left.
## - `enabled: bool` (true): false for a row that cannot be taken now (too dear, nothing to
##   strike...): it is dimmed and keeps its place, its price still shown.
## - `sold: String` (""): a word ("sold", "taken"; `true` gives "sold") for a row that is
##   gone: it is dimmed and struck through, the word stands where the price was, and it
##   cannot be taken.
## - `why: String`: why the row cannot be taken, shown in the note line while the selection
##   (or the pointer, which moves the selection) is on it.
## - `detail: String`: a second line of small writing (what the ware does), shown under the
##   rows while the row is selected; a sentence long is fine, it wraps. (It has its own
##   place at the foot, kept for the longest one, so that no row moves as the selection
##   does.)
## - `section: String`: makes the row a section heading ("Cards") instead; it takes no other
##   key and the selection skips it. It still counts in the indices.
##
## Properties: `accent` (Palette.JEKYLL or Palette.HYDE: the light a subclass may draw its
## own controls in; the rows look the same whoever has the table), `note` (the hint line at
## the foot), `lead` (the opening line under the heading), `active` (takes keys and clicks),
## `deep` (the deeper veil of a sheet laid over a screen), `centred` (false sets the words at
## the left, for a list with controls at its right), `dense` (closer section headings),
## `max_height` (see below).
##
## Methods: `set_heading(text)`, `set_purse(sovereigns, salt = -1)`,
## `set_rows(rows, keep_selection = true)`, `selected()`, `select(index)`,
## `move_selection(step)`, `choose()`.
##
## Signals: `row_chosen(index)` (a row that can be taken was taken; the index is the row's
## place in the rows given to set_rows), `back()` (Escape).
##
## Up and Down (or the pointer) move the selection over every row but the section headings,
## also over the ones that cannot be taken, so that their `why` can be read; Enter or Space
## (let go), or a click (let go over the same row) take the row if it can be taken. While it
## is held down the row's diamonds close in and its words sink a pixel. Giving the rows
## again (after a purchase) keeps the selection on the same index, or on the nearest row to
## it. To show another list on the same panel and come back: `set_rows(other, false)`, and
## later `set_rows(wares, false)` then `select(index_of_the_row_that_opened_it)`.
##
## The caller places the panel's top left corner and may set a larger width. The panel sets
## its own height from what it holds and widens itself if the writing needs it. It grows
## down to `max_height`, or, when that is 0, to a little above the bottom of the window;
## past that the rows scroll under the heading: the keys keep the selection in view and the
## mouse wheel scrolls.

## A row that can be taken was taken: its index in the rows given to set_rows.
signal row_chosen(index: int)
## Escape was pressed: leave the panel, or the list opened from a row.
signal back

const PAD := 48.0 # the veil's padding at the sides, to the writing
const PAD_Y := 30.0 # and above and below
const VEIL_FADE_Y := 26.0 # the veil fades out over this at its top and bottom
const VEIL_SIDE := 0.2 # and over this much of its width at each side
const ROW_HEIGHT := 44.0
const DENSE_ROW_HEIGHT := 44.0
const SECTION_HEIGHT := 30.0
const DENSE_SECTION_HEIGHT := 26.0
const PLATE_ROOM := 14.0 # above and below the plate, inside its row
const HEADING_GAP := 14.0 # between the heading's divider and what follows
const DIVIDER_GAP := 12.0 # between the heading's words and its divider
const LEAD_GAP := 10.0 # under the opening line
const DETAIL_GAP := 8.0 # over and under the rule between the rows and the second line
const DIAMOND_GAP := 14.0 # between a chosen row's words and a diamond
const DIAMOND_SLIDE := 10.0 # how far further out a diamond starts as it slides in
const HELD_IN := 6.0 # how far a held row's diamonds move inward
const WRAP_WIDTH := 360.0 # the least room a panel with wrapped writing gives it
const WINDOW_EDGE := 12.0 # kept clear under the panel when it grows to the window
const FADE := 16.0 # how far the rows fade at an edge they scroll past

## Kept for the subclasses' own controls (the settings sheet's), in the built-in face.
const ROW_SIZE := 20

const ROW := MenuStyle.Style.ROW
const HINT := MenuStyle.Style.HINT

## The light of a subclass's own controls: Palette.JEKYLL or Palette.HYDE. The rows do not
## change with it.
@export var accent := Palette.JEKYLL:
	set(value):
		accent = value
		_redraw()

## A line of small writing under the rows (how to use the panel), or "" for none. While the
## selection is on a row that cannot be taken, that row's `why` stands here instead.
@export var note := "":
	set(value):
		note = value
		_fit()

## The opening line, in small writing under the heading (it wraps), or "" for none.
@export var lead := "":
	set(value):
		lead = value
		_fit()

## While false the panel shows but does not take keys or clicks.
@export var active := true:
	set(value):
		active = value
		if not active:
			_key_held = false
			_pressed_row = -1
			_redraw()

## The deeper veil, for a sheet laid over a screen (with a scrim of its own behind it).
@export var deep := false:
	set(value):
		deep = value
		queue_redraw()

## False sets the rows' words at the left, for a list with controls at the right of its
## rows. A list with prices, or a subclass's (which draws its own controls on the rows), has
## its words at the left whatever this says.
@export var centred := true:
	set(value):
		centred = value
		_fit()

## The most the panel's height may be before its rows scroll; 0 lets it grow to a little
## above the bottom of the window.
@export var max_height := 0.0:
	set(value):
		max_height = value
		_fit()

## Closer section headings, for a page with many wares: more of it shows before the list
## has to scroll.
@export var dense := false:
	set(value):
		dense = value
		_row_height = DENSE_ROW_HEIGHT if dense else ROW_HEIGHT
		_section_height = DENSE_SECTION_HEIGHT if dense else SECTION_HEIGHT
		_fit()

var _row_size := ROW_SIZE
var _row_height := ROW_HEIGHT
var _section_height := SECTION_HEIGHT
var _heading := ""
var _sovereigns := -1
var _salt := -1
var _rows: Array[Dictionary] = []
var _selected := -1
## The hint line at the foot stands in the middle even when the rows' words are at the left
## (a sheet's, whose hint names its keys).
var _note_centred := false
## The built-in face, for what a subclass draws of its own.
var _font: Font = ThemeDB.fallback_font
## The rows are drawn on this child, which cuts them off where they scroll out of view.
var _list := Control.new()
## Each row's top in the list (before scrolling) and its height.
var _tops := PackedFloat32Array()
var _heights := PackedFloat32Array()
var _content_height := 0.0
var _view_height := 0.0
var _scroll := 0.0
var _foot_height := 0.0
## The room kept under the rows for the selected row's second line: the longest one's.
var _detail_height := 0.0
var _fitting := false
## True when the rows' words stand at the left (prices, or `centred` false).
var _words_left := false
## The row drawn as the plate, -1 if none, and the plate.
var _forward := -1
var _plate: MenuPlate
var _plate_state := -1
## How far the chosen row's diamonds have slid in, 0 to 1.
var _slide := 1.0
var _slide_tween: Tween
## Enter or Space held down on the selected row; the row a click went down on.
var _key_held := false
var _pressed_row := -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_list.clip_contents = true
	_list.draw.connect(_draw_list)
	add_child(_list, false, Node.INTERNAL_MODE_FRONT)
	item_rect_changed.connect(_fit)
	get_viewport().size_changed.connect(_fit)
	_fit()


## The writing at the top of the panel.
func set_heading(text: String) -> void:
	_heading = text
	_fit()


## What is held, shown to the right of the heading: sovereigns (with a coin) and doses of
## salt. A number below 0 is not shown.
func set_purse(sovereigns: int, salt: int = -1) -> void:
	_sovereigns = sovereigns
	_salt = salt
	_fit()


## Gives the panel its rows (see the top of this file for a row's keys). The first time, or
## with `keep_selection` false, the selection goes to the first row that can be taken and
## the list to its top; otherwise the selection stays on the same index, or the nearest row
## to it that is not a section heading.
func set_rows(rows: Array, keep_selection: bool = true) -> void:
	var was := _selected
	_rows.clear()
	_forward = -1
	for given: Dictionary in rows:
		var sold: Variant = given.get("sold", "")
		var row := {
			text = String(given.get("text", "")),
			price = int(given.get("price", -1)),
			enabled = bool(given.get("enabled", true)),
			sold = (Text.say("screens.panel.sold") if sold else "") if sold is bool else String(sold),
			why = String(given.get("why", "")),
			detail = String(given.get("detail", "")),
			section = given.has("section"),
		}
		if row.section:
			row.text = String(given.section)
		elif _forward < 0 and bool(given.get("forward", false)):
			_forward = _rows.size()
		_rows.append(row)
	_make_plate()
	_pressed_row = -1
	if keep_selection and was >= 0:
		_selected = _nearest(was)
	else:
		_selected = _first()
		_scroll = 0.0
	_fit()
	_reveal(_selected)


## The selected row's index, -1 if there is no row to select.
func selected() -> int:
	return _selected


## Selects a row by its index and brings it into view. A section heading, or an index that
## is not a row's, is ignored.
func select(index: int) -> void:
	_select(index, true)


## Moves the selection by `step` rows (negative is up), skipping section headings and going
## round at the ends.
func move_selection(step: int) -> void:
	var was := _selected
	for i in absi(step):
		select(_step_from(_selected, signi(step)))
	if _selected != was:
		_tick()


# The tick of the selection moving: the alley's (Hyde's accent) is damper and lower.
func _tick() -> void:
	Sfx.play("hover_h" if accent == Palette.HYDE else "hover_j", Sfx.vary(), 0.35)


## Takes the selected row, as Enter does. Nothing happens if it cannot be taken.
func choose() -> void:
	if _can_take(_selected):
		row_chosen.emit(_selected)
	else:
		Sfx.play("refuse")


func _can_take(index: int) -> bool:
	if index < 0 or index >= _rows.size():
		return false
	var row := _rows[index]
	return not row.section and row.enabled and row.sold.is_empty()


func _can_select(index: int) -> bool:
	return index >= 0 and index < _rows.size() and not _rows[index].section


func _select(index: int, reveal: bool) -> void:
	if not _can_select(index):
		return
	if index != _selected:
		_key_held = false
		_slide_in()
	_selected = index
	if reveal:
		_reveal(index)
	_redraw()


# The chosen row's diamonds slide in from a little further out.
func _slide_in() -> void:
	if _slide_tween:
		_slide_tween.kill()
		_slide_tween = null
	var time := MenuStyle.motion_time()
	if time <= 0.0 or not is_inside_tree():
		_slide = 1.0
		return
	_slide = 0.0
	_slide_tween = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_slide_tween.tween_method(func(t: float) -> void:
		_slide = t
		_list.queue_redraw(), 0.0, 1.0, time)


## The first row that can be taken; if none can, the first that is not a section heading.
func _first() -> int:
	for i in _rows.size():
		if _can_take(i):
			return i
	return _step_from(-1, 1)


## The row at `index` if it can be selected, or the nearest one to it, looking down first.
func _nearest(index: int) -> int:
	var count := _rows.size()
	if count == 0:
		return -1
	var at := clampi(index, 0, count - 1)
	for distance in count:
		if _can_select(at + distance):
			return at + distance
		if _can_select(at - distance):
			return at - distance
	return -1


func _step_from(from: int, direction: int) -> int:
	var count := _rows.size()
	if count == 0:
		return -1
	var at := from
	for i in count:
		at = posmod(at + direction, count)
		if _can_select(at):
			return at
	return -1


func _unhandled_input(event: InputEvent) -> void:
	if not active or not is_visible_in_tree():
		return
	var key := event as InputEventKey
	if not key:
		return
	if not key.pressed:
		# Enter or Space let go takes the row it went down on.
		if _key_held and key.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			_key_held = false
			# Handled first: what the row does may change the screen, and take this panel
			# out of the tree.
			get_viewport().set_input_as_handled()
			_redraw()
			choose()
		return
	match key.keycode:
		KEY_UP:
			move_selection(-1)
		KEY_DOWN:
			move_selection(1)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			if not key.echo:
				_key_held = true
				_redraw()
		KEY_ESCAPE:
			# Left to the screen when nothing listens for it here.
			if key.echo or back.get_connections().is_empty():
				return
			get_viewport().set_input_as_handled()
			back.emit()
			return
		_:
			return
	get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	if not active:
		return
	var motion := event as InputEventMouseMotion
	if motion:
		var hovered := _row_at(motion.position)
		if hovered != _selected:
			# Not brought into view: the list must not run away under the pointer.
			if _can_select(hovered):
				_tick()
			_select(hovered, false)
		return
	var button := event as InputEventMouseButton
	if not button:
		return
	if button.button_index == MOUSE_BUTTON_LEFT and not button.pressed:
		# Let go over the row it went down on: the row is taken.
		var was := _pressed_row
		_pressed_row = -1
		_redraw()
		if was >= 0 and _row_at(button.position) == was:
			accept_event()
			choose()
		return
	if not button.pressed:
		return
	match button.button_index:
		MOUSE_BUTTON_LEFT:
			var clicked := _row_at(button.position)
			if _can_select(clicked):
				_select(clicked, false)
				_pressed_row = clicked
				_redraw()
				accept_event()
		MOUSE_BUTTON_WHEEL_UP:
			_scroll_by(-_row_height)
			accept_event()
		MOUSE_BUTTON_WHEEL_DOWN:
			_scroll_by(_row_height)
			accept_event()


## True while the row is held down, by a key or by the mouse.
func _is_held(index: int) -> bool:
	return index == _selected and (_key_held or _pressed_row == index)


## The row under a point of the panel, -1 if none or if it is scrolled out of view.
func _row_at(point: Vector2) -> int:
	var top := _list_top()
	if point.y < top or point.y > top + _view_height:
		return -1
	if point.x < 0.0 or point.x > size.x:
		return -1
	# By the rows' full heights: there is no dead line between two rows.
	var y := point.y - top + _scroll
	for i in _rows.size():
		if y >= _tops[i] and y < _tops[i] + _heights[i]:
			return i
	return -1


func _has_heading() -> bool:
	return not _heading.is_empty() or _purse_width() > 0.0


## Under the heading's divider (or the top padding when there is no heading).
func _heading_bottom() -> float:
	if not _has_heading():
		return PAD_Y
	return PAD_Y + _line_height(MenuStyle.Style.HEADING) + DIVIDER_GAP + MenuStyle.DIAMOND_SIZE * 0.5 \
			+ HEADING_GAP


## Where the rows begin, under the heading and the opening line.
func _list_top() -> float:
	var top := _heading_bottom()
	if not lead.is_empty():
		top += _wrapped_height(lead, HINT) + LEAD_GAP
	return top


## A row's place in the panel, as it is scrolled.
func _row_rect(index: int) -> Rect2:
	var top := _list_top() + _tops[index] - _scroll
	return Rect2(0.0, top, size.x, _heights[index])


## How wide writing is in the built-in face (for a subclass's own controls).
func _text_width(text: String, font_size: int) -> float:
	return _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


func _line_height(style: MenuStyle.Style) -> float:
	return MenuStyle.font(style).get_height(MenuStyle.size(style))


## The height of small writing wrapped to the panel's width.
func _wrapped_height(text: String, style: MenuStyle.Style) -> float:
	return MenuStyle.font(style).get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT,
			size.x - 2.0 * PAD, MenuStyle.size(style)).y


## What stands at the right of a row: its price, "free", or the word of a row that is gone.
func _price_text(row: Dictionary) -> String:
	if not row.sold.is_empty():
		return row.sold
	if row.price == 0:
		return Text.say("screens.panel.free")
	return str(row.price) if row.price > 0 else ""


func _purse_width() -> float:
	var number := MenuStyle.Style.NUMBER
	var width := 0.0
	if _sovereigns >= 0:
		width += 16.0 + MenuStyle.width(number, str(_sovereigns))
	if _salt >= 0:
		if width > 0.0:
			width += 18.0
		width += 16.0 + MenuStyle.width(number, str(_salt)) + 5.0 \
				+ MenuStyle.width(HINT, Text.say("screens.panel.salt"))
	return width


## The room a row's right end takes: its price or word, and the coin.
func _price_width(row: Dictionary) -> float:
	var price := _price_text(row)
	if price.is_empty():
		return 0.0
	if not row.sold.is_empty():
		return MenuStyle.width(MenuStyle.Style.VALUE, price)
	return MenuStyle.width(MenuStyle.Style.NUMBER, price) + (14.0 if row.price > 0 else 0.0)


## Each row's top and height in the list.
func _layout() -> void:
	_tops.resize(_rows.size())
	_heights.resize(_rows.size())
	var at := 0.0
	for i in _rows.size():
		var height := _height_of(i)
		_tops[i] = at
		_heights[i] = height
		at += height
	_content_height = at
	_scroll = clampf(_scroll, 0.0, maxf(0.0, _content_height - _view_height))


func _height_of(index: int) -> float:
	if _rows[index].section:
		return _section_height
	if index == _forward:
		return MenuPlate.HEIGHT + 2.0 * PLATE_ROOM
	return _row_height


## Scrolls the list so that a row shows whole, with the section heading over it if it is
## the first under one.
func _reveal(index: int) -> void:
	if index < 0 or index >= _rows.size():
		return
	var top := _tops[index]
	var bottom := _tops[index] + _heights[index]
	var first := index
	while first > 0 and _rows[first - 1].section:
		first -= 1
	if bottom - _tops[first] <= _view_height:
		top = _tops[first]
	# Clear of the fade at an edge the list goes on past.
	if top - FADE < _scroll:
		_scroll = top - FADE
	elif bottom + FADE > _scroll + _view_height:
		_scroll = bottom + FADE - _view_height
	_scroll = clampf(_scroll, 0.0, maxf(0.0, _content_height - _view_height))
	_redraw()


func _scroll_by(amount: float) -> void:
	_scroll = clampf(_scroll + amount, 0.0, maxf(0.0, _content_height - _view_height))
	_redraw()


## The most the panel's height may be.
func _height_limit() -> float:
	if max_height > 0.0:
		return max_height
	if not is_inside_tree():
		return INF
	return get_viewport_rect().size.y - global_position.y - WINDOW_EDGE


## Sets the height to what the panel holds (up to the limit, past which the rows scroll),
## and the width to at least what it needs.
func _fit() -> void:
	if _fitting:
		return
	_fitting = true
	# Wide enough for every line of writing that does not wrap.
	var heading_width := MenuStyle.width(MenuStyle.Style.HEADING, _heading)
	var width := heading_width
	if _purse_width() > 0.0:
		# The heading stands in the middle, the purse at the right: room for it each side.
		width += 2.0 * (_purse_width() + (24.0 if not _heading.is_empty() else 0.0))
	width = maxf(width, MenuStyle.width(HINT, note))
	var wraps := not lead.is_empty()
	# A panel that draws more on its rows (a subclass's controls at their right) keeps the
	# words at the left, as `centred` false does.
	_words_left = not centred or get_script() != PlacePanel
	for row in _rows:
		if not row.section and not _price_text(row).is_empty():
			_words_left = true
	# A chosen row's diamonds, with room to slide in, each side of its words.
	var marks := 2.0 * (DIAMOND_GAP + MenuStyle.DIAMOND_SIZE + DIAMOND_SLIDE)
	for i in _rows.size():
		var row := _rows[i]
		if row.section:
			width = maxf(width, MenuStyle.width(MenuStyle.Style.TAG, row.text) + 30.0)
			continue
		if i == _forward and _plate:
			# The plate, with its band and tails reaching into the veil's padding.
			width = maxf(width, _plate.get_combined_minimum_size().x + 2.0 * (MenuPlate.OVERHANG.x - PAD))
			continue
		var price_width := _price_width(row)
		width = maxf(width, MenuStyle.width(ROW, row.text) + marks + (price_width + 16.0 if price_width > 0.0 else 0.0))
		wraps = wraps or not row.detail.is_empty() or not row.why.is_empty()
	if wraps:
		width = maxf(width, WRAP_WIDTH)
	var least_width := ceilf(width + 2.0 * PAD)
	if size.x < least_width:
		size.x = least_width

	# The writing that wraps, at that width. Room is kept for the longest second line, so
	# that the panel keeps its height as the selection moves.
	var rows_height := 0.0
	_detail_height = 0.0
	var foot_lines := 0.0 if note.is_empty() else _line_height(HINT)
	for i in _rows.size():
		var row := _rows[i]
		rows_height += _height_of(i)
		if not row.detail.is_empty():
			_detail_height = maxf(_detail_height, _wrapped_height(row.detail, HINT))
		if not row.why.is_empty():
			foot_lines = maxf(foot_lines, _wrapped_height(row.why, HINT))
	_foot_height = 6.0 + foot_lines if foot_lines > 0.0 else 0.0
	var around := _list_top() + _foot_height + PAD_Y
	if _detail_height > 0.0:
		around += 2.0 * DETAIL_GAP + _detail_height
	var list_height := rows_height
	var limit := maxf(_height_limit(), around + 3.0 * _row_height)
	var height := minf(around + list_height, limit)
	_view_height = height - around
	_layout()

	custom_minimum_size = Vector2(least_width, height)
	size = Vector2(maxf(size.x, least_width), height)
	# The child's place is kept on whole pixels; the rest is added where the rows are drawn.
	_list.position = Vector2(0.0, floorf(_list_top()))
	_list.size = Vector2(size.x, _view_height + _list_top() - _list.position.y)
	_fitting = false
	_redraw()


func _redraw() -> void:
	queue_redraw()
	_list.queue_redraw()
	_place_plate()


## Makes the plate for the row marked as the way forward, or takes it away.
func _make_plate() -> void:
	if _forward < 0:
		if _plate:
			_plate.queue_free()
			_plate = null
		return
	if not _plate:
		_plate = MenuPlate.new()
		# A picture of the row: the panel takes the keys and the pointer, and tells it its look.
		_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_list.add_child(_plate, false, Node.INTERNAL_MODE_FRONT)
		_plate_state = -1
	_plate.text = _rows[_forward].text
	_plate.focus_mode = Control.FOCUS_NONE
	_plate.size = _plate.get_combined_minimum_size()


## Puts the plate in its row's place, and gives it the look of the row's state.
func _place_plate() -> void:
	if not _plate or _forward < 0 or _forward >= _tops.size():
		return
	var rect := _row_rect(_forward)
	_plate.size = _plate.get_combined_minimum_size()
	_plate.position = Vector2(roundf((size.x - _plate.size.x) * 0.5),
			roundf(rect.position.y + PLATE_ROOM - _list.position.y))
	var state := MenuPlate.State.REST
	if not _can_take(_forward):
		state = MenuPlate.State.OFF
	elif _is_held(_forward):
		state = MenuPlate.State.HELD
	elif _selected == _forward:
		state = MenuPlate.State.CHOSEN
	if state != _plate_state:
		_plate.pin_state(state, _plate_state < 0)
		_plate_state = state


## Wrapped small writing with its shadow, from its top left corner.
func _draw_wrapped(canvas: CanvasItem, at: Vector2, text: String, style: MenuStyle.Style, colour: Color,
		width: float, centre := false) -> void:
	var face := MenuStyle.font(style)
	var px := MenuStyle.size(style)
	var align := HORIZONTAL_ALIGNMENT_LEFT if _words_left and not centre else HORIZONTAL_ALIGNMENT_CENTER
	var base := at + Vector2(0.0, face.get_ascent(px))
	canvas.draw_multiline_string(face, base + MenuStyle.SHADOW, text, align, width, px, -1,
			Color(Palette.OUTLINE, colour.a))
	canvas.draw_multiline_string(face, base, text, align, width, px, -1, colour)


func _draw() -> void:
	# The veil: no box and no border, a ground that fades out at the sides and ends.
	MenuStyle.draw_band(self, Rect2(Vector2.ZERO, size), MenuStyle.VEIL_DEEP if deep else MenuStyle.VEIL,
			size.x * VEIL_SIDE, VEIL_FADE_Y)

	var x := PAD
	var inner := size.x - 2.0 * PAD
	if _has_heading():
		# The heading in the middle over its divider: a quiet rule with a diamond at its middle.
		var heading_mid := PAD_Y + _line_height(MenuStyle.Style.HEADING) * 0.5
		MenuStyle.draw_label(self, Vector2(size.x * 0.5, heading_mid), _heading, MenuStyle.Style.HEADING,
				Palette.CHALK)
		var purse := _purse_width()
		if purse > 0.0:
			_draw_purse(Vector2(size.x - PAD - purse, heading_mid))
		var rule_y := PAD_Y + _line_height(MenuStyle.Style.HEADING) + DIVIDER_GAP
		MenuStyle.draw_quiet_rule(self, Vector2(x, rule_y), Vector2(size.x - PAD, rule_y))
		MenuStyle.draw_diamond(self, Vector2(size.x * 0.5, rule_y), Palette.CHALK_3)

	if not lead.is_empty():
		_draw_wrapped(self, Vector2(x, _heading_bottom()), lead, HINT, Palette.CHALK_2, inner)

	# Under the rows, past a quiet rule: the selected row's second line.
	if _detail_height > 0.0:
		var rule_y := _list_top() + _view_height + DETAIL_GAP
		MenuStyle.draw_quiet_rule(self, Vector2(x, rule_y), Vector2(size.x - PAD, rule_y))
		if _can_select(_selected) and not _rows[_selected].detail.is_empty():
			_draw_wrapped(self, Vector2(x, rule_y + DETAIL_GAP), _rows[_selected].detail, HINT,
					Palette.CHALK_2, inner)

	# The foot: why the selected row cannot be taken, or else the hint.
	var foot_top := size.y - PAD_Y - _foot_height + 6.0
	var why := ""
	if _can_select(_selected) and not _can_take(_selected):
		why = _rows[_selected].why
	if not why.is_empty():
		_draw_wrapped(self, Vector2(x, foot_top), why, HINT, Palette.WARN, inner)
	elif not note.is_empty():
		_draw_wrapped(self, Vector2(x, foot_top), note, HINT, Palette.CHALK_2, inner, _note_centred)


## What is held, from `at` (the left end, at the middle of the heading's line) to the right.
func _draw_purse(at: Vector2) -> void:
	var number := MenuStyle.Style.NUMBER
	var left := HORIZONTAL_ALIGNMENT_LEFT
	var x := at.x
	var mid := at.y
	if _sovereigns >= 0:
		draw_circle(Vector2(x + 5.0, mid), 5.0, Palette.GOLD)
		x += 16.0
		MenuStyle.draw_label(self, Vector2(x, mid), str(_sovereigns), number, Palette.GOLD, left)
		x += MenuStyle.width(number, str(_sovereigns)) + 18.0
	if _salt >= 0:
		# A crystal of salt.
		var c := Vector2(x + 5.0, mid)
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -6), c + Vector2(4.5, -2.5),
				c + Vector2(4.5, 2.5), c + Vector2(0, 6), c + Vector2(-4.5, 2.5),
				c + Vector2(-4.5, -2.5)]), Palette.SALT)
		x += 16.0
		MenuStyle.draw_label(self, Vector2(x, mid), str(_salt), number, Palette.SALT, left)
		x += MenuStyle.width(number, str(_salt)) + 5.0
		MenuStyle.draw_label(self, Vector2(x, mid), Text.say("screens.panel.salt"), HINT, Palette.CHALK_2, left)


## The rows, drawn on the child that cuts them off at the list's edges.
func _draw_list() -> void:
	# From the panel's coordinates to the child's.
	var shift := Vector2(0.0, -_list.position.y)
	for i in _rows.size():
		var rect := _row_rect(i)
		rect.position += shift
		if rect.end.y < 0.0 or rect.position.y > _list.size.y:
			continue
		if _rows[i].section:
			_draw_section(i, rect)
		elif i != _forward:
			_draw_row(i, rect)

	var hidden := _content_height - _view_height
	if hidden <= 0.5:
		return
	# More rows than show: they fade into the veil at an edge they go on past, and a thumb
	# at the right shows how far down the list is.
	var top := _list_top() + shift.y
	var ground := MenuStyle.VEIL_DEEP
	var clear := Color(ground, 0.0)
	if _scroll > 0.5:
		_list.draw_polygon(_quad(Rect2(PAD * 0.5, top, size.x - PAD, FADE)),
				PackedColorArray([ground, ground, clear, clear]))
	if _scroll < hidden - 0.5:
		_list.draw_polygon(_quad(Rect2(PAD * 0.5, top + _view_height - FADE, size.x - PAD, FADE)),
				PackedColorArray([clear, clear, ground, ground]))
	var thumb := maxf(24.0, _view_height * _view_height / _content_height)
	var thumb_top := top + (_view_height - thumb) * _scroll / hidden
	var thumb_x := size.x - PAD * 0.5
	_list.draw_rect(Rect2(thumb_x, top, 2.0, _view_height), Palette.NIGHT_3)
	_list.draw_rect(Rect2(thumb_x, thumb_top, 2.0, thumb), Palette.CHALK_3)


func _quad(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end,
			Vector2(rect.position.x, rect.end.y)])


func _draw_section(index: int, rect: Rect2) -> void:
	var tag := MenuStyle.Style.TAG
	var text: String = _rows[index].text
	var mid := rect.end.y - 5.0 - MenuStyle.size(tag) * 0.5
	MenuStyle.draw_label(_list, Vector2(PAD, mid), text, tag, Palette.CHALK_3, HORIZONTAL_ALIGNMENT_LEFT)
	# A quiet rule from the writing to the list's right end.
	var from := PAD + MenuStyle.width(tag, text) + 10.0
	if from < size.x - PAD:
		MenuStyle.draw_quiet_rule(_list, Vector2(from, mid), Vector2(size.x - PAD, mid))


func _draw_row(index: int, rect: Rect2) -> void:
	var row := _rows[index]
	var chosen := index == _selected
	var can_take := _can_take(index)
	var held := _is_held(index)
	var mid := rect.get_center().y
	var price := _price_text(row)
	var words_width := MenuStyle.width(ROW, row.text)
	var marks := DIAMOND_GAP + MenuStyle.DIAMOND_SIZE * 0.5
	var left := size.x * 0.5 - words_width * 0.5
	if _words_left:
		left = PAD + marks + DIAMOND_SLIDE * 0.5
	var colour := Palette.CHALK_3
	if can_take:
		colour = Palette.HOT if chosen else Palette.CHALK_2
	if chosen:
		# A diamond each side, slid in from a little further out; closer in while held. A
		# row that cannot be taken is chosen with bare ones.
		var out := DIAMOND_SLIDE * (1.0 - _slide) - (HELD_IN if held else 0.0)
		var l := Vector2(left - marks - out, mid)
		var r := Vector2(left + words_width + marks + out, mid)
		if can_take:
			MenuStyle.draw_diamond(_list, l, Color(Palette.JEKYLL, _slide))
			MenuStyle.draw_diamond(_list, r, Color(Palette.HYDE, _slide))
		else:
			MenuStyle.draw_bare_diamond(_list, l, Color(Palette.CHALK_3, _slide))
			MenuStyle.draw_bare_diamond(_list, r, Color(Palette.CHALK_3, _slide))
	var at := Vector2(left, mid + (1.0 if held else 0.0))
	MenuStyle.draw_label(_list, at, row.text, ROW, colour, HORIZONTAL_ALIGNMENT_LEFT)

	var right := size.x - PAD
	if not row.sold.is_empty():
		# Gone: the word stands where the price was, and the words are struck through.
		MenuStyle.draw_label(_list, Vector2(right, mid), price, MenuStyle.Style.VALUE, Palette.CHALK_3,
				HORIZONTAL_ALIGNMENT_RIGHT)
		_list.draw_line(Vector2(left - 2.0, mid), Vector2(left + words_width + 2.0, mid), Palette.CHALK_3, 1.5)
	elif not price.is_empty():
		var number := MenuStyle.Style.NUMBER
		var price_colour := Palette.GOLD
		if not row.enabled:
			price_colour.a = 0.5
		MenuStyle.draw_label(_list, Vector2(right, mid), price, number, price_colour, HORIZONTAL_ALIGNMENT_RIGHT)
		if row.price > 0:
			# A small coin before the price.
			_list.draw_circle(Vector2(right - MenuStyle.width(number, price) - 8.0, mid), 4.0, price_colour)
