class_name RemoteDials
## Rule changes sent by the server, read from the text of its answer. Nothing here asks the
## network. A text is taken whole or not at all: one unknown name or one value outside its
## limits, and the game's own numbers stand.

## The longest text that is read.
const MAX_TEXT := 4096
## The longest id of a set of changes.
const MAX_ID := 40

## The numbers the server may change, each with its least and its most. A row of whole
## numbers is for a whole-number rule: a fraction for it is refused.
const LIMITS := {
	"target_scale": [0.5, 2.0],
	"first_night_scale": [0.5, 3.0],
	"salt_start": [0, 8],
	"salt_price": [1, 8],
	"salt_rise": [0, 3],
	"unused_play_pay": [0, 3],
	"alley_markup": [0, 5],
	"plays": [3, 6],
	# DISCARD has room for five tally marks beside its word, and the Hearth adds one.
	"discards": [1, 4],
	"max_discard": [1, 5],
	"habit_chips": [0, 40],
	"habit_mult": [1, 6],
	"temper_chips": [0, 40],
	"temper_mult": [0, 4],
}


## Reads the server's answer, `{"id": "...", "changes": {name: number}, "send": true}`, as
## {ok, id, changes, send}. `changes` can be given to Rules.new_run as it is: whole numbers
## are ints. When the text cannot be used, ok is false, id is "" and changes is empty.
## `send` is true unless the text is an object that says false.
static func read(text: String) -> Dictionary:
	var out := {"ok": false, "id": "", "changes": {}, "send": true}
	if text.length() > MAX_TEXT:
		return out
	# An instance, not JSON.parse_string: a text that is not JSON must not print an error.
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		return out
	var data: Dictionary = json.data
	if data.get("send") is bool and not data.send:
		out.send = false
	var id: Variant = data.get("id")
	if not id is String or id.length() > MAX_ID:
		return out
	var given: Variant = data.get("changes")
	if not given is Dictionary:
		return out
	var changes := {}
	for name: Variant in given:
		if not name is String or not LIMITS.has(name):
			return out
		var value: Variant = given[name]
		if not (value is int or value is float) or not is_finite(value):
			return out
		var limits: Array = LIMITS[name]
		if value < limits[0] or value > limits[1]:
			return out
		if limits[0] is int:
			if value != floor(value):
				return out
			changes[name] = int(value)
		else:
			changes[name] = float(value)
	if not RulesDials.problems(changes).is_empty():
		return out
	out.ok = true
	out.id = id
	out.changes = changes
	return out
