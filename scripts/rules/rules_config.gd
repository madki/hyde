class_name RulesConfig
## Every key of the card game's rules, and the numbers that belong to a card, a hand, a night
## or an instrument; their names and texts are in text/rules.csv, read through the functions
## at the end. Nothing here changes during a run. The numbers a tuning pass may want
## to change are in RulesDials.

## The rules' version, kept by hand: change it whenever a rule or a number changes.
const RULES_VERSION := "2026.11.26.2"

## The three symbols, in the order every tie between symbols is settled by.
const ROOTS: Array[String] = ["lamp", "heart", "mirror"]
## A Root card has a symbol and a side: paper is Jekyll's, ink is Hyde's. The symbol's name,
## its sides' names and the part of the man it stands for are in text/rules.csv: read them
## through root_label(), root_paper(), root_ink() and root_domain().
const ROOT := {"lamp": {}, "heart": {}, "mirror": {}}

const FACTORS: Array[String] = ["cup", "eye", "lock", "pen", "cane"]
## A Common Factor has no side: it takes the name of the man at the table (paper: Jekyll,
## ink: Hyde), read through factor_name(). `unlock` is the dawn it joins the pool at, 0 for
## one that is there from the start. A text of a Factor, an instrument or a night may name a
## number of RulesDials in braces: factor_text() and the others put the run's number in.
const FACTOR := {
	"cup": {"unlock": 0},
	"eye": {"unlock": 0},
	"lock": {"unlock": 0},
	"pen": {"unlock": 1},
	"cane": {"unlock": 2},
}

## The hands of each stance. When a play fits several, the highest chips x mult counts. A
## hand's name is read through hand_name(), as are "thought" (a play of Factors only) and
## "pass" (nothing in hand could be played).
const HANDS := {
	"jekyll": {
		"spark": {"chips": 15, "mult": 2, "row": "one"},
		"rumination": {"chips": 25, "mult": 2, "row": "pair"},
		"goodwork": {"chips": 30, "mult": 3, "row": "two"},
		"dogma": {"chips": 40, "mult": 3, "row": "three"},
		"lucid": {"chips": 55, "mult": 5, "row": "all"},
		"sublimation": {"chips": 25, "mult": 2, "row": "sub"},
	},
	"hyde": {
		"stirring": {"chips": 20, "mult": 3, "row": "one"},
		"fixation": {"chips": 35, "mult": 5, "row": "pair"},
		"lapse": {"chips": 25, "mult": 3, "row": "two"},
		"mania": {"chips": 60, "mult": 7, "row": "three"},
		"turmoil": {"chips": 40, "mult": 4, "row": "all"},
	},
}
## The patterns of active Roots, and the hand each stance makes of them. A pattern's words are
## read through row_label().
const ROWS := [
	{"key": "one", "jekyll": "spark", "hyde": "stirring"},
	{"key": "pair", "jekyll": "rumination", "hyde": "fixation"},
	{"key": "two", "jekyll": "goodwork", "hyde": "lapse"},
	{"key": "three", "jekyll": "dogma", "hyde": "mania"},
	{"key": "all", "jekyll": "lucid", "hyde": "turmoil"},
	{"key": "sub", "jekyll": "sublimation", "hyde": ""},
]

## The instruments' prices and whose they are. Names and texts: instrument_name() and
## instrument_text().
const INSTRUMENTS := {
	"spirit": {"price": 5, "whose": "lab"},
	"notebook": {"price": 5, "whose": "lab"},
	"balance": {"price": 6, "whose": "lab"},
	"saucers": {"price": 7, "whose": "lab"},
	"hcane": {"price": 0, "whose": "his"},
	"cheque": {"price": 0, "whose": "his"},
}
const LAB_INSTRUMENTS: Array[String] = ["spirit", "notebook", "balance", "saucers"]
const HIS_INSTRUMENTS: Array[String] = ["hcane", "cheque"]
const MAX_INSTRUMENTS := 3

## The starting deck, 12 cards, all on paper: 8 Paper Roots and 4 Common Factors.
const STARTING_DECK: Array[String] = [
	"lamp", "lamp", "lamp", "heart", "heart", "heart", "mirror", "mirror", "cup", "cup", "eye", "lock",
]
## The Ink Roots that join the first time Hyde has the table: 2 Corruption, 1 Madness, 1 Brutality.
const FIRST_ARRIVAL: Array[String] = ["lamp", "lamp", "heart", "mirror"]

const CARD_PRICE := 3
const STRIKE_PAPER := 4
const STRIKE_INK := 8

## The five nights: two ordinary rounds, then a scene that bends one rule (`twist`).
## `targets` are a night's plain targets: what a round asks is these by the numbers' scale
## (see `targets()`), the first night by `first_night_scale`.
## `brings` is the Ink Root two copies of which join at that night's dawn ("habit": his
## highest-Habit Root, "": none). `unlocks` is the Factor that joins the pool at that dawn.
## A night's title and what its scene bends: night_title() and twist_text().
const NIGHTS := [
	{"targets": [1000, 1500, 2200], "twist": "", "brings": "heart", "unlocks": "pen"},
	{"targets": [3000, 4500, 6500], "twist": "hunted", "brings": "mirror", "unlocks": "cane"},
	{"targets": [8500, 12500, 18000], "twist": "tight", "brings": "habit", "unlocks": ""},
	{"targets": [21000, 30000, 42000], "twist": "window", "brings": "", "unlocks": ""},
	{"targets": [45000, 60000, 80000], "twist": "last", "brings": "", "unlocks": ""},
]

## The nights' targets before they were raised: what a run asks when its numbers say
## `earlier_targets`, so that recorded runs and worked sums made on them still stand.
const EARLIER_TARGETS := [
	[1000, 1500, 2200], [3000, 4200, 5500], [6500, 9000, 13000], [14000, 19000, 26000], [24000, 30000, 40000],
]

## The score targets of a night's three rounds, for these numbers.
static func targets(dials: RulesDials, night: int) -> Array:
	var base: Array = EARLIER_TARGETS[night] if dials.earlier_targets > 0 else NIGHTS[night].targets
	var scale := dials.first_night_scale if night == 0 else dials.target_scale
	if scale == 1.0:
		return base.duplicate()
	var out: Array = []
	for t: int in base:
		out.append(maxi(50, int(floor(t * scale / 50.0 + 0.5)) * 50))
	return out


## The name of a symbol: Cloak, Quill, Cane.
static func root_label(sym: String) -> String:
	return Text.say("rules.root." + sym + ".label")


## The name of a symbol's Paper Root, Jekyll's.
static func root_paper(sym: String) -> String:
	return Text.say("rules.root." + sym + ".paper")


## The name of a symbol's Ink Root, Hyde's.
static func root_ink(sym: String) -> String:
	return Text.say("rules.root." + sym + ".ink")


## The name of a Root of `sym`, on paper or in ink.
static func root_name(sym: String, ink: bool) -> String:
	return root_ink(sym) if ink else root_paper(sym)


## The part of the man a symbol stands for (shown nowhere yet).
static func root_domain(sym: String) -> String:
	return Text.say("rules.root." + sym + ".domain")


## The name of a Factor's symbol.
static func factor_label(kind: String) -> String:
	return Text.say("rules.factor." + kind + ".label")


## A Factor's name while Jekyll has the table.
static func factor_paper(kind: String) -> String:
	return Text.say("rules.factor." + kind + ".paper")


## A Factor's name while Hyde has the table.
static func factor_ink(kind: String) -> String:
	return Text.say("rules.factor." + kind + ".ink")


## A Factor's name in the words of the man at the table.
static func factor_name(kind: String, stance: String) -> String:
	return factor_ink(kind) if stance == "hyde" else factor_paper(kind)


## What a Factor does, in the words of the man at the table.
static func factor_text(kind: String, stance: String, dials: RulesDials) -> String:
	var side := ".ink_text" if stance == "hyde" else ".paper_text"
	return Text.say("rules.factor." + kind + side, dials.to_dict())


## The name of a hand, by its key in HANDS, or "thought" or "pass".
static func hand_name(key: String) -> String:
	return Text.say("rules.hand." + key + ".name")


## The name of a play of Factors only.
static func thought_name() -> String:
	return hand_name("thought")


## The words for a pattern of ROWS, by its key.
static func row_label(row: String) -> String:
	return Text.say("rules.row." + row + ".label")


## The name of an instrument.
static func instrument_name(key: String) -> String:
	return Text.say("rules.instrument." + key + ".name")


## What an instrument does.
static func instrument_text(key: String, dials: RulesDials) -> String:
	return Text.say("rules.instrument." + key + ".text", dials.to_dict())


## A night's title, `night` counted from 0.
static func night_title(night: int) -> String:
	return Text.say("rules.night." + str(night + 1) + ".title")


## What a night's scene bends, `night` counted from 0.
static func twist_text(night: int, dials: RulesDials) -> String:
	return Text.say("rules.night." + str(night + 1) + ".twist", dials.to_dict())
