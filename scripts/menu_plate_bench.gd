extends Control
## The plate's four states side by side, to check them in a still:
## `tools/shot.sh /abs/plate.png res://scenes/menu_plate_bench.tscn [args]`.
##
## - (no argument): over the title's street. At rest and cannot be pressed sit on the lit
##   brick wall, the brightest part of it, to judge the label against the band.
## - `--dark`: the same over a dark ground.
## - `--live`: no state pinned, so the plates answer the pointer and keys (run the scene).
## - `--zoom=2`: drawn that many times larger about the top-left plate.

const PLATES := [
	# Label, state, centre.
	["Leave", MenuPlate.State.CHOSEN, Vector2(300.0, 300.0)],
	["Close the journal", MenuPlate.State.HELD, Vector2(300.0, 410.0)],
	["Begin", MenuPlate.State.REST, Vector2(920.0, 300.0)],
	["Close", MenuPlate.State.OFF, Vector2(920.0, 410.0)],
]

@onready var _street: Control = $Street
@onready var _ground: ColorRect = $Ground
@onready var _plates: Control = $Plates


func _ready() -> void:
	var dark := Shot.has_arg("dark")
	_street.visible = not dark
	_ground.visible = dark
	var live := Shot.has_arg("live")
	for p: Array in PLATES:
		var plate := MenuPlate.new()
		plate.text = p[0]
		plate.disabled = p[1] == MenuPlate.State.OFF
		_plates.add_child(plate)
		plate.position = (p[2] as Vector2) - plate.get_combined_minimum_size() * 0.5
		if not live:
			plate.pin_state(p[1])
		plate.pressed.connect(func() -> void: print("pressed: ", plate.text))
	var zoom := float(Shot.arg("zoom")) if Shot.has_arg("zoom") else 1.0
	if zoom > 1.0:
		_plates.scale = Vector2(zoom, zoom)
		_plates.position = -Vector2(100.0, 230.0) * (zoom - 1.0)
	if live and Shot.has_arg("choose"):
		# Focus the plate whose label is given, as Tab would, to see it chosen by keys.
		for plate: MenuPlate in _plates.get_children():
			if plate.text == Shot.arg("choose"):
				plate.grab_focus()
	if Shot.has_arg("probe"):
		_probe()
		return
	Shot.run_if_requested(self)


## Prints how far a plate's tails reach, frame by frame, as it is chosen and then let go:
## once over MenuStyle's time, once with Reduce flashes on. Then quits.
func _probe() -> void:
	var plate: MenuPlate = _plates.get_child(2)
	plate.pin_state(-1)
	for reduce: bool in [false, true]:
		ArenaPace.reduce_flashes = reduce
		for focus: bool in [true, false]:
			if focus:
				plate.grab_focus()
			else:
				plate.release_focus()
			var reach := PackedStringArray()
			var start := Time.get_ticks_msec()
			for i in 12:
				reach.append("%d ms %.1f" % [Time.get_ticks_msec() - start, plate.tail_reach()])
				await get_tree().process_frame
			print("reduce flashes %s, %s: %s" % [reduce, "chosen" if focus else "at rest", ", ".join(reach)])
	get_tree().quit()
