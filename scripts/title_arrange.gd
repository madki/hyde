class_name TitleArrange
extends Control
## A tool for composing the title screen, not part of the game: run the game with `--arrange`
## and it lies over the title, where it takes the mouse.
##
##   drag the name          moves the name, its small line and its plate
##   wheel over the name    makes them larger or smaller
##   drag the menu          moves the menu
##
## The places are shown at the top, printed, and written to `user://title_arrange.txt` after
## every change: the name's as `Wordmark.RECT` (pixels of the street's 1920 x 1080 picture),
## the menu's as its distance from the window's bottom right corner, as scenes/title.tscn
## holds it. Copy them there to keep them.

const SAVE := "user://title_arrange.txt"
const STEP := 1.03 # one notch of the wheel

var _wordmark: Wordmark
var _panel: Control
var _held: Control # what is being dragged
var _note := Label.new()


func _init(wordmark: Wordmark) -> void:
	_wordmark = wordmark


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_panel = get_parent().get_node_or_null("Panel") as Control
	_note.position = Vector2(12.0, 8.0)
	_note.add_theme_font_size_override("font_size", 13)
	_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_note)
	resized.connect(_report)
	_report.call_deferred()


func _gui_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	var motion := event as InputEventMouseMotion
	if button and button.button_index == MOUSE_BUTTON_LEFT:
		_held = _under(button.position) if button.pressed else null
	elif button and button.pressed and _under(button.position) == _wordmark \
			and button.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var by := STEP if button.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / STEP
		var r := _wordmark.rect
		_wordmark.rect = Rect2(r.get_center() - r.size * by * 0.5, r.size * by)
		_report()
	elif motion and _held == _wordmark:
		var r := _wordmark.rect
		r.position += motion.relative * 1920.0 / _wordmark.on_screen(Vector2(1920.0, 0.0)).distance_to(
				_wordmark.on_screen(Vector2.ZERO))
		_wordmark.rect = r
		_report()
	elif motion and _held == _panel and _panel:
		_panel.position += motion.relative
		_report()


# The menu or the name, whichever lies under `point`.
func _under(point: Vector2) -> Control:
	if _panel and _panel.get_rect().has_point(point):
		return _panel
	var corner := _wordmark.on_screen(_wordmark.rect.position)
	if Rect2(corner, _wordmark.on_screen(_wordmark.rect.end) - corner).has_point(point):
		return _wordmark
	return null


func _report() -> void:
	var r := _wordmark.rect
	var text := "name: Rect2(%.0f, %.0f, %.0f, %.0f)" % [r.position.x, r.position.y, r.size.x, r.size.y]
	if _panel:
		var corner := size - _panel.get_rect().end
		text += "\nmenu: %.0f from the right, %.0f from the bottom" % [corner.x, corner.y]
	_note.text = text + "\ndrag the name or the menu; wheel over the name to resize it"
	print(text)
	var file := FileAccess.open(SAVE, FileAccess.WRITE)
	if file:
		file.store_string(text + "\n")
