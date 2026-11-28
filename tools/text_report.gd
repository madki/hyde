extends SceneTree
## Started by tools/text.sh. Prints every row of the string tables under text/, file by file in
## row order: its key, its length, its limit and OVER when it runs past it; for the story's rows,
## the seconds the pen takes to write the line. Then the count over the limit in each file.
## A limit in words "(page)" or "(letter)" counts every row of the page or the letter: the rows
## whose keys differ only in their last part. Nothing is written to disk.

const FILES := ["story", "teach", "notices", "hover", "help", "rules", "screens", "common"]
const STEP := 1.0 / 60.0


var _done := false


# The game's autoloads, which the pen's sound needs, are up by the first frame.
func _process(_delta: float) -> bool:
	if not _done:
		_done = true
		_report()
	return true


func _report() -> void:
	var over := {}
	for name: String in FILES:
		var rows := _rows(name)
		over[name] = 0
		print("== text/%s.csv (%d rows)" % [name, rows.size()])
		for row: Dictionary in rows:
			var limit: String = row.get("_limit", "")
			var most := limit.to_int()
			var length := _length(row, rows)
			var line := "%s | %d | %s" % [row.key, length, limit if limit != "" else "-"]
			if most > 0 and length > most:
				line += " | OVER"
				over[name] += 1
			if name == "story" and row.get("_hand", "") != "":
				line += " | %.1f s" % _pen_seconds(row.en, row._hand)
			print(line)
	print("== over the limit")
	for name: String in FILES:
		print("%s: %d" % [name, over[name]])
	quit(0)


# The row's length in the limit's unit: letters, or the words of the row, its page or its letter.
func _length(row: Dictionary, rows: Array) -> int:
	var limit: String = row.get("_limit", "")
	if not limit.contains("words"):
		return String(row.en).length()
	if not (limit.contains("(page)") or limit.contains("(letter)")):
		return _words(row.en)
	var head := String(row.key).rsplit(".", true, 1)[0]
	var words := 0
	for other: Dictionary in rows:
		if String(other.key).rsplit(".", true, 1)[0] == head:
			words += _words(other.en)
	return words


func _words(text: String) -> int:
	return text.split(" ", false).size()


# How long the pen takes to write `text` in `hand`, until the whole line waits on the page.
func _pen_seconds(text: String, hand: String) -> float:
	var entry: Control = load("res://scripts/story_entry.gd").new()
	entry.write(text, hand)
	var seconds := 0.0
	while not entry.is_waiting() and seconds < 120.0:
		entry.pass_time(STEP, STEP)
		seconds += STEP
	entry.free()
	return seconds


func _rows(name: String) -> Array:
	var f := FileAccess.open("res://text/%s.csv" % name, FileAccess.READ)
	if f == null:
		return []
	var header := f.get_csv_line()
	var rows := []
	while not f.eof_reached():
		var cells := f.get_csv_line()
		if cells.size() == 1 and cells[0] == "":
			continue
		var row := {}
		for i in header.size():
			row[header[i]] = cells[i] if i < cells.size() else ""
		rows.append(row)
	return rows
