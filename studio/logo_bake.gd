extends SceneTree
## Bakes the logo's drawing into the sheet its scene colours, art/logo/logo_card.png
## (shaders/logo_card.gdshader): a card with the game's initial on it and a star in the
## letter, cut across by one stroke. The drawing is dark lines on a white sheet (CREDITS.md
## names it; the drawing itself is not in the repository):
##
##   godot --headless --path . -s studio/logo_bake.gd -- /abs/path/logo.png
##
## The sheet says what each pixel belongs to, and the scene gives it its colour:
##
##   R = the drawing's lines, the star among them
##   G = the card: everything inside its outline, and the outline but for its outer edge
##       (`INSIDE`)
##   B = the body of the letter, between its outer line and its inner one
##
## Found by filling: what can be reached from the sheet's corner without crossing a line is
## outside the card (the breaks in its outline are closed first), and the letter's body is
## what can be reached from a place in its stem and
## a place in its bowl (`BODY_AT`: the stroke cuts the body in two, and the two are joined again
## under it). The stroke runs on past
## the card at both ends; those tails are thin, and are taken off the card by wearing it down
## and growing it back.
##
## It also prints where the stroke's two ends and the star are, as shares of the sheet, for
## scripts/logo_card.gd.

const OUT := "res://art/logo/logo_card.png"
const WORK := 1024 # the drawing is made this size
const SIDE := 768 # and its middle, this wide, is kept
const DARK := 0.4 # how dark a pixel is before it counts as part of a line
## Places inside the letter's body, as shares of the kept sheet: the stem and the bowl.
const BODY_AT: Array[Vector2] = [Vector2(0.392, 0.488), Vector2(0.634, 0.488)]
const CLOSE := 6 # breaks in the card's outline are narrower than twice this, in pixels
const INSIDE := 3 # how far inside the outline's outer edge the card's colour stops, in pixels
const TAIL := 5 # the stroke's tails are thinner than twice this, in pixels
const SPECK := 300 # a patch of ink with fewer pixels than this is a speck, not a mark
const JOIN := 7 # the stroke is narrower than twice this where it crosses the letter
const UNDER_LINE := 3 # how far the letter's body is grown, to lie under its own lines

var _ink := PackedFloat32Array()


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("the drawing's path is needed")
		quit(1)
		return
	var img := Image.load_from_file(args[0])
	if img == null:
		push_error("cannot read " + args[0])
		quit(1)
		return
	img.convert(Image.FORMAT_RGBA8)
	img.resize(WORK, WORK, Image.INTERPOLATE_LANCZOS)
	var edge := (WORK - SIDE) / 2
	img = img.get_region(Rect2i(edge, edge, SIDE, SIDE))
	var n := SIDE * SIDE
	_ink.resize(n)
	var dark := PackedByteArray()
	dark.resize(n)
	for i in n:
		var c := img.get_pixel(i % SIDE, i / SIDE)
		_ink[i] = clampf((1.0 - c.get_luminance()) * c.a, 0.0, 1.0)
		dark[i] = 1 if _ink[i] > DARK else 0

	# Outside the card: all that the corner reaches without crossing a line.
	var clear := PackedByteArray()
	clear.resize(n)
	for i in n:
		clear[i] = 1 - dark[i]
	var outside := _fill(clear, [0])
	# The card's outline is broken where the stroke crosses it: the breaks are closed first, by
	# growing the lines, so that the corner does not reach into the card; then the card is worn
	# back to its size.
	var closed := _spread(dark, CLOSE, true)
	for i in n:
		closed[i] = 1 - closed[i]
	var beyond := _fill(closed, [0])
	var card := PackedByteArray()
	card.resize(n)
	for i in n:
		card[i] = 1 - beyond[i]
	card = _spread(card, CLOSE, false)
	card = _spread(_spread(card, TAIL, false), TAIL, true)
	# Kept a little inside the outline's outer edge, so that no colour shows beyond the line.
	card = _spread(card, INSIDE, false)

	var seeds: Array[int] = []
	for at in BODY_AT:
		var i := int(at.y * SIDE) * SIDE + int(at.x * SIDE)
		if dark[i] == 1 or outside[i] == 1:
			push_error("%s is not inside the letter" % at)
		seeds.append(i)
	# Grown past the stroke and worn back, so that its two parts join under it; then grown a
	# little, to lie under its own lines.
	var body := _spread(_spread(_fill(clear, seeds), JOIN, true), JOIN, false)
	body = _spread(body, UNDER_LINE, true)
	var body_size := 0
	var card_size := 0
	for i in n:
		body[i] = body[i] & card[i]
		body_size += body[i]
		card_size += card[i]
	print("the letter's body is %.1f%% of the card" % (100.0 * body_size / card_size))

	# The star is the most compact of the marks: the one that fits in the smallest square.
	var patches := _patches(dark)
	var star_patch := -1
	var star_fits := SIDE * 2
	for k in patches.order.size():
		var box: Rect2i = patches.boxes[k]
		if patches.sizes[k] > SPECK and box.size.x + box.size.y < star_fits:
			star_fits = box.size.x + box.size.y
			star_patch = patches.order[k]
	var star_sum := Vector2.ZERO
	var star_size := 0
	var top := Vector2i(0, SIDE)
	var bottom := Vector2i(0, -1)
	for i in n:
		var at := Vector2i(i % SIDE, i / SIDE)
		if patches.label[i] == star_patch:
			star_sum += Vector2(at)
			star_size += 1
		elif dark[i] == 1:
			if at.y < top.y:
				top = at
			if at.y > bottom.y:
				bottom = at
	var star: Vector2 = star_sum / float(star_size) / float(SIDE)
	print("the star reaches %.4f of the sheet from its middle" % (star_fits * 0.25 / SIDE))
	print("the stroke runs from (%.4f, %.4f) to (%.4f, %.4f); the star is at (%.4f, %.4f)" % [
			float(top.x) / SIDE, float(top.y) / SIDE, float(bottom.x) / SIDE, float(bottom.y) / SIDE,
			star.x, star.y])

	var out := Image.create(SIDE, SIDE, false, Image.FORMAT_RGB8)
	var card_soft := _soften(card)
	var body_soft := _soften(body)
	for i in n:
		out.set_pixel(i % SIDE, i / SIDE, Color(_ink[i], card_soft[i], body_soft[i]))
	DirAccess.make_dir_recursive_absolute(OUT.get_base_dir())
	out.save_png(OUT)
	print("baked ", OUT)
	quit()


## What `from` reaches through the pixels where `open` is 1, going up, down and sideways.
func _fill(open: PackedByteArray, from: Array) -> PackedByteArray:
	var reached := PackedByteArray()
	reached.resize(open.size())
	var todo := PackedInt32Array(from)
	for i in from:
		reached[i] = 1
	while not todo.is_empty():
		var i := todo[todo.size() - 1]
		todo.remove_at(todo.size() - 1)
		var x := i % SIDE
		for j: int in [i - SIDE, i + SIDE, i - 1 if x > 0 else -1, i + 1 if x < SIDE - 1 else -1]:
			if j >= 0 and j < open.size() and open[j] == 1 and reached[j] == 0:
				reached[j] = 1
				todo.append(j)
	return reached


## `mask` grown by `by` pixels every way (`grow`) or worn down by as much.
func _spread(mask: PackedByteArray, by: int, grow: bool) -> PackedByteArray:
	var want := 1 if grow else 0
	var out := mask
	for across in 2:
		var src := out
		out = src.duplicate()
		for i in src.size():
			if src[i] == want:
				continue
			var x := i % SIDE
			var y := i / SIDE
			for d in range(-by, by + 1):
				var xx := x + (d if across == 0 else 0)
				var yy := y + (0 if across == 0 else d)
				if xx >= 0 and xx < SIDE and yy >= 0 and yy < SIDE and src[yy * SIDE + xx] == want:
					out[i] = want
					break
	return out


## `mask` with soft edges, 0..1.
func _soften(mask: PackedByteArray) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(mask.size())
	for i in mask.size():
		var x := i % SIDE
		var y := i / SIDE
		var sum := 0
		var count := 0
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var xx := x + dx
				var yy := y + dy
				if xx >= 0 and xx < SIDE and yy >= 0 and yy < SIDE:
					sum += mask[yy * SIDE + xx]
					count += 1
		out[i] = float(sum) / count
	return out


## The patches of ink that hang together: `label` gives each pixel its patch (0 = no ink),
## `order` the patches from the largest down, `sizes` how many pixels each of those has and
## `boxes` the room it takes.
func _patches(dark: PackedByteArray) -> Dictionary:
	var label := PackedInt32Array()
	label.resize(dark.size())
	var found: Array = [] # [size, patch]
	var next := 1
	for start in dark.size():
		if dark[start] == 0 or label[start] != 0:
			continue
		var size := 0
		var box := Rect2i(start % SIDE, start / SIDE, 1, 1)
		var todo := PackedInt32Array([start])
		label[start] = next
		while not todo.is_empty():
			var i := todo[todo.size() - 1]
			todo.remove_at(todo.size() - 1)
			size += 1
			var x := i % SIDE
			box = box.expand(Vector2i(x, i / SIDE))
			for j: int in [i - SIDE, i + SIDE, i - 1 if x > 0 else -1, i + 1 if x < SIDE - 1 else -1]:
				if j >= 0 and j < dark.size() and dark[j] == 1 and label[j] == 0:
					label[j] = next
					todo.append(j)
		found.append([size, next, box])
		next += 1
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var order: Array[int] = []
	var sizes: Array[int] = []
	var boxes: Array[Rect2i] = []
	for f: Array in found:
		sizes.append(f[0])
		order.append(f[1])
		boxes.append(f[2])
	return {"label": label, "order": order, "sizes": sizes, "boxes": boxes}
