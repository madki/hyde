class_name HelpPages
## The help book's pages: what HelpBook shows. Each page's heading and paragraphs are rows of
## the string table `text/help.csv`, `help.<n>.title` and `help.<n>.1`, `.2`… in order, MOST_WORDS
## words at most in all. A name in braces is filled in from the rules (see `values`), so no
## name of a card or a hand and no number of the rules is written there. PAGES holds, for each
## page, which picture HelpBook lays beside the words, made from the table's own parts.
##
## Pages are counted from 1, as the book shows them.

## The most words a page may hold.
const MOST_WORDS := 60
## The space that keeps a number on one line with what it counts. It parts two words as any
## space does.
const NO_BREAK := "\u00a0"

const PAGES: Array[Dictionary] = [
	{"picture": "board"},
	{"picture": "round"},
	{"picture": "hands"},
	{"picture": "men"},
	{"picture": "gauges"},
]

## The Roots that show each pattern of RulesConfig.ROWS, by the pattern's key: a symbol, with
## `*` after it for its Ink twin. For the table of hands, and for a hand laid out in cards.
const PATTERNS := {
	"one": ["lamp"],
	"pair": ["lamp", "lamp"],
	"two": ["lamp", "heart"],
	"three": ["lamp", "lamp", "lamp"],
	"all": ["lamp", "heart", "mirror"],
	"sub": ["lamp", "lamp*"],
}


## How many pages the book has.
static func count() -> int:
	return PAGES.size()


## The number of the page that fits the moment on a table (RulesView.table()): the gauges'
## when a gauge is what the player last looked at, the two men's while a drink is on offer,
## and otherwise the first.
static func page_for(table: Dictionary, gauge_last: bool) -> int:
	if gauge_last:
		return _page_of("gauges")
	if bool(table.get("draught", {}).get("ok", false)):
		return _page_of("men")
	return 1


## The row that counts a round's discards: with one a round its `.one` row is said.
const DISCARDS_ROW := "help.2.3"


## The heading of page `number`.
static func title(number: int) -> String:
	return Text.say("help." + str(number) + ".title")


## The paragraphs of page `number` with the rules' names and numbers in them: its rows
## `help.<n>.1`, `.2`… up to the first that is not there.
static func words(number: int, dials: RulesDials) -> Array[String]:
	var filled := values(dials)
	var out: Array[String] = []
	var key := "help." + str(number) + "." + str(out.size() + 1)
	while TranslationServer.translate(key) != key:
		# One discard a round is said without its number.
		out.append(Text.say(key + ".one" if key == DISCARDS_ROW and dials.discards == 1 else key, filled))
		key = "help." + str(number) + "." + str(out.size() + 1)
	return out


## How many words page `number` holds.
static func word_count(number: int, dials: RulesDials) -> int:
	var n := 0
	for paragraph in words(number, dials):
		n += paragraph.replace(NO_BREAK, " ").split(" ", false).size()
	return n


## What the names in braces stand for: the rules' names (RulesConfig) and the run's numbers.
static func values(dials: RulesDials) -> Dictionary:
	var labels: Array = []
	for sym: String in RulesConfig.ROOTS:
		labels.append(RulesConfig.root_label(sym))
	return {
		"max_play": dials.max_play,
		"plays": dials.plays,
		"discards": dials.discards,
		"nights": Text.number(RulesConfig.NIGHTS.size()),
		"rounds": Text.number((RulesConfig.NIGHTS[0].targets as Array).size()),
		"limit": dials.restraint_limit,
		"breakout": dials.breakout_roots,
		"symbols": Text.say("help.symbols", {"first": labels[0], "second": labels[1], "third": labels[2]}),
		"turn": RulesConfig.hand_name("sublimation"),
		"cap": dials.craving_cap,
		"craving_chips": dials.craving_chips,
		"habit_chips": dials.habit_chips,
		"habit_mult": dials.habit_mult,
		"temper_chips": dials.temper_chips,
		"temper_mult": dials.temper_mult,
	}


## The key of the hand of `stance` ("jekyll" or "hyde") that gives the most, chips times mult.
static func best_hand(stance: String) -> String:
	var hands: Dictionary = RulesConfig.HANDS[stance]
	var best := ""
	for key: String in hands:
		if best == "" or int(hands[key].chips) * int(hands[key].mult) > int(hands[best].chips) * int(hands[best].mult):
			best = key
	return best


## The Roots that show a hand, as the data cards are made from (ArenaTravel.make_card):
## those of its pattern, each worth what a Root is at a run's start.
static func cards_of(stance: String, hand: String, dials: RulesDials) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for mark: String in PATTERNS[RulesConfig.HANDS[stance][hand].row]:
		out.append(root(mark.trim_suffix("*"), mark.ends_with("*") or stance == "hyde", dials, out.size()))
	return out


## One Root as the data a card is made from: the Paper Root of `sym`, or its Ink twin.
static func root(sym: String, ink: bool, dials: RulesDials, id: int = 0) -> Dictionary:
	return {"id": id, "t": "root", "key": sym, "ink": ink, "name": RulesConfig.root_name(sym, ink),
			"chips": dials.root_chips, "text": ""}


static func _page_of(picture: String) -> int:
	for i in PAGES.size():
		if PAGES[i].picture == picture:
			return i + 1
	return 1
