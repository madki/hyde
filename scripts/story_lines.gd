class_name StoryLines
extends RefCounted
## Every line of the story that is written as an entry, keyed by the moment it belongs to.
## Each line: `key`, the key of its words in text/story.csv; `hand`, whose hand writes it
## ("jekyll" or "hyde"); `by`, whose words they are (always "stevenson"); and `from`, the
## chapter of the book.
## Every line is Stevenson's words unchanged: a line may begin and end inside a sentence,
## but nothing within it is altered and nothing is added. A moment with no apt line has no key.
##
## LETTERS holds the letter shown at each of the four endings, as a list of parts in order:
## `key`, `hand`, `by` and `from` as for a line, and `role` ("greeting", "body" or
## "signature"). A part may be `struck` (a name with a stroke through it) or `broken` (the
## line stops short, and the pen rests before the next part). Each part is its own cut from
## the book; nothing is written between them.
##
## `line` and `letter` give each line and part with its words as `text`, from the table.

const STATEMENT := "Henry Jekyll’s Full Statement of the Case"
const LANYON := "Dr. Lanyon’s Narrative"
const SEARCH := "Search for Mr. Hyde"
const LETTER := "Incident of the Letter"
const INCIDENT_LANYON := "Incident of Dr. Lanyon"
const LAST_NIGHT := "The Last Night"

const LINES := {
	# The run's first pages, and the draught.
	"opening.1": {
		"key": "story.opening.1",
		"hand": "jekyll", "by": "stevenson", "from": STATEMENT,
	},
	"opening.2": {
		"key": "story.opening.2",
		"hand": "jekyll", "by": "stevenson", "from": STATEMENT,
	},
	"opening.3": {
		"key": "story.opening.3",
		"hand": "jekyll", "by": "stevenson", "from": STATEMENT,
	},
	"first_draught": {
		"key": "story.first_draught",
		"hand": "hyde", "by": "stevenson", "from": LANYON,
	},
	# The five nights' openings.
	"night.1": {
		"key": "story.night.1",
		"hand": "jekyll", "by": "stevenson", "from": STATEMENT,
	},
	"night.2": {
		"key": "story.night.2",
		"hand": "jekyll", "by": "stevenson", "from": STATEMENT,
	},
	"night.3": {
		"key": "story.night.3",
		"hand": "jekyll", "by": "stevenson", "from": STATEMENT,
	},
	"night.4": {
		"key": "story.night.4",
		"hand": "jekyll", "by": "stevenson", "from": STATEMENT,
	},
	"night.5": {
		"key": "story.night.5",
		"hand": "jekyll", "by": "stevenson", "from": STATEMENT,
	},
	# Dawns: the laboratory's when Jekyll held the table, the back alley's when Hyde did.
	"dawn.1.lab": {
		"key": "story.dawn.1.lab",
		"hand": "jekyll", "by": "stevenson", "from": STATEMENT,
	},
	"dawn.2.lab": {
		"key": "story.dawn.2.lab",
		"hand": "jekyll", "by": "stevenson", "from": STATEMENT,
	},
	"dawn.3.lab": {
		"key": "story.dawn.3.lab",
		"hand": "jekyll", "by": "stevenson", "from": STATEMENT,
	},
	"dawn.4.lab": {
		"key": "story.dawn.4.lab",
		"hand": "jekyll", "by": "stevenson", "from": STATEMENT,
	},
	"dawn.1.alley": {
		"key": "story.dawn.1.alley",
		"hand": "hyde", "by": "stevenson", "from": STATEMENT,
	},
	"dawn.2.alley": {
		"key": "story.dawn.2.alley",
		"hand": "hyde", "by": "stevenson", "from": STATEMENT,
	},
	"dawn.3.alley": {
		"key": "story.dawn.3.alley",
		"hand": "hyde", "by": "stevenson", "from": STATEMENT,
	},
	"dawn.4.alley": {
		"key": "story.dawn.4.alley",
		"hand": "hyde", "by": "stevenson", "from": STATEMENT,
	},
	# The large moments.
	"arrival": {
		"key": "story.arrival",
		"hand": "hyde", "by": "stevenson", "from": STATEMENT,
	},
	"breakout": {
		"key": "story.breakout",
		"hand": "hyde", "by": "stevenson", "from": STATEMENT,
	},
	"window": {
		"key": "story.window",
		"hand": "hyde", "by": "stevenson", "from": STATEMENT,
	},
	# The four endings.
	"ending.jekyll": {
		"key": "story.ending.jekyll",
		"hand": "jekyll", "by": "stevenson", "from": STATEMENT,
	},
	"ending.hyde": {
		"key": "story.ending.hyde",
		"hand": "hyde", "by": "stevenson", "from": STATEMENT,
	},
	"ending.succumbed": {
		"key": "story.ending.succumbed",
		"hand": "jekyll", "by": "stevenson", "from": STATEMENT,
	},
	"ending.unmet": {
		"key": "story.ending.unmet",
		"hand": "jekyll", "by": "stevenson", "from": STATEMENT,
	},
}


const LETTERS := {
	# He lives, and shuts his door.
	"jekyll": [
		{"key": "story.letter.jekyll.1", "hand": "jekyll", "by": "stevenson", "from": LAST_NIGHT, "role": "greeting"},
		{"key": "story.letter.jekyll.2", "hand": "jekyll", "by": "stevenson", "from": INCIDENT_LANYON, "role": "body"},
		{"key": "story.letter.jekyll.3", "hand": "jekyll", "by": "stevenson", "from": INCIDENT_LANYON, "role": "body"},
		{"key": "story.letter.jekyll.4", "hand": "jekyll", "by": "stevenson", "from": INCIDENT_LANYON, "role": "body"},
		{"key": "story.letter.jekyll.5", "hand": "jekyll", "by": "stevenson", "from": LAST_NIGHT, "role": "signature"},
	],
	# Hyde, safe in his mantle, writes to the man who saw him change.
	"hyde": [
		{"key": "story.letter.hyde.1", "hand": "hyde", "by": "stevenson", "from": LANYON, "role": "greeting"},
		{"key": "story.letter.hyde.2", "hand": "hyde", "by": "stevenson", "from": STATEMENT, "role": "body"},
		{"key": "story.letter.hyde.3", "hand": "hyde", "by": "stevenson", "from": STATEMENT, "role": "body"},
		{"key": "story.letter.hyde.4", "hand": "hyde", "by": "stevenson", "from": STATEMENT, "role": "body"},
		{"key": "story.letter.hyde.5", "hand": "hyde", "by": "stevenson", "from": LETTER, "role": "signature"},
	],
	# Jekyll's last note, broken off; Hyde steps into his shoes and signs over his name.
	"succumbed": [
		{"key": "story.letter.succumbed.1", "hand": "jekyll", "by": "stevenson", "from": LAST_NIGHT, "role": "greeting"},
		{"key": "story.letter.succumbed.2", "hand": "jekyll", "by": "stevenson", "from": LAST_NIGHT, "role": "body", "broken": true},
		{"key": "story.letter.succumbed.3", "hand": "hyde", "by": "stevenson", "from": SEARCH, "role": "body"},
		{"key": "story.letter.succumbed.4", "hand": "jekyll", "by": "stevenson", "from": LAST_NIGHT, "role": "signature", "struck": true},
		{"key": "story.letter.succumbed.5", "hand": "hyde", "by": "stevenson", "from": LETTER, "role": "signature"},
	],
	# A composed order for the old salt that loses its composure.
	"unmet": [
		{"key": "story.letter.unmet.1", "hand": "jekyll", "by": "stevenson", "from": LAST_NIGHT, "role": "greeting"},
		{"key": "story.letter.unmet.2", "hand": "jekyll", "by": "stevenson", "from": LAST_NIGHT, "role": "body"},
		{"key": "story.letter.unmet.3", "hand": "jekyll", "by": "stevenson", "from": LAST_NIGHT, "role": "body"},
		{"key": "story.letter.unmet.4", "hand": "jekyll", "by": "stevenson", "from": LAST_NIGHT, "role": "body", "broken": true},
		{"key": "story.letter.unmet.5", "hand": "jekyll", "by": "stevenson", "from": LAST_NIGHT, "role": "body"},
		{"key": "story.letter.unmet.6", "hand": "jekyll", "by": "stevenson", "from": LAST_NIGHT, "role": "signature"},
	],
}


## The line for `key`, with its words as `text`, or an empty Dictionary if there is none.
static func line(key: String) -> Dictionary:
	if not LINES.has(key):
		return {}
	return _worded(LINES[key])


## The opening line of night `no` (1 to 5).
static func night(no: int) -> Dictionary:
	return line("night.%d" % no)


## The line for the dawn after night `no` (1 to 4), spent at `place` ("lab" or "alley").
static func dawn(no: int, place: String) -> Dictionary:
	return line("dawn.%d.%s" % [no, place])


## Every key in the table.
static func keys() -> Array:
	return LINES.keys()


## The letter for ending `id` ("jekyll", "hyde", "succumbed" or "unmet"), as its parts in
## order, or an empty Array if there is none.
static func letter(id: String) -> Array:
	var parts := []
	for part: Dictionary in LETTERS.get(id, []):
		parts.append(_worded(part))
	return parts


# A copy of `entry` with its words as `text`.
static func _worded(entry: Dictionary) -> Dictionary:
	var out := entry.duplicate()
	out["text"] = Text.say(entry.key)
	return out
