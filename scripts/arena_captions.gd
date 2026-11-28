class_name ArenaCaptions
## The caption lines of the card moments, in one place: a card joining the deck, a man
## bringing Roots to the hand, and a Root changing side. Each takes the names the engine gives
## (in the stance the table is in) and writes the line; it works out no rule.

## The number words, kept for the help book's page until it reads them with Text.number.
const NUMBERS := ["no", "one", "two", "three", "four", "five", "six", "seven", "eight"]
## The causes of `joins` that are his first arrival, each a group of four.
const ARRIVALS := ["arrival", "first_breakout", "first_window", "first_other"]


## Why cards join the deck, for `joins`:
## - "arrival": his first arrival (a group of four), by a drink.
## - "first_breakout": his first arrival by a breakout, with no drink: the same four.
## - "first_window": his first arrival by night 4's window, with no drink: the same four.
## - "first_other": his first arrival by a road not known here: the same four.
## - "breakout": a breakout's two.
## - "rollover": a copy of a Root whose Craving rolled over into a Habit.
## - "no_paper": a drink with no Paper Root left to stain.
## - "dawn": his two Roots at dawn.
## - "reward", "bought": a card taken after a won round, or bought.
static func joins(cause: String, names: Array) -> String:
	if cause in ARRIVALS:
		return Text.say("notices.joins.arrival")
	match cause:
		"breakout", "dawn":
			return Text.say("notices.joins." + cause, {"names": _capital(list(names))})
		"rollover":
			return Text.say("notices.joins.rollover", {"name": _first(names)})
		"no_paper":
			return Text.say("notices.joins.no_paper", {"name": _capital(_a(_first(names)))})
	# A reward or a card bought.
	if names.size() == 1:
		return Text.say("notices.joins.card.one", {"name": _first(names)})
	return Text.say("notices.joins.card.many", {"names": _capital(list(names))})


## The notice shown when Roots of his join the deck by a rule: {title, lines}, the lines being
## why they join, what it means, and the line as it will stand (`paper` and `ink` Roots once
## they have joined). `cause` is one of those of `joins` but "reward" and "bought", which show
## no notice; `symbol` is the label of the symbol whose Craving rolled over, for "rollover".
static func joins_notice(cause: String, paper: int, ink: int,
		symbol: String = "") -> Dictionary:
	if not cause in ARRIVALS + ["breakout", "rollover", "no_paper"]:
		cause = "dawn"
	return {"title": Text.say("notices.arrival." + cause + ".title"),
		"lines": [Text.say("notices.arrival." + cause + ".1", {"symbol": symbol}),
		Text.say("notices.ink_means"), line_stands(paper, ink)]}


## The line as it will stand.
static func line_stands(paper: int, ink: int) -> String:
	return Text.say("notices.line.stands", {"paper": paper, "ink": ink})


## Why a gauge grew, said while its new value stands beside it: `cause` is "rollover" (a
## Craving of three became a Habit) or "turn" (Tame the Other), `symbol` the symbol's name.
static func grows(cause: String, symbol: String) -> String:
	if cause == "turn":
		return Text.say("notices.grows.turn", {"name": RulesConfig.HANDS.jekyll.sublimation.name})
	return Text.say("notices.grows.rollover", {"symbol": symbol})


## A man brings Roots to the hand: `man` is his name, `names` what he brings.
static func brings(man: String, names: Array) -> String:
	if names.is_empty():
		return Text.say("notices.brings.none")
	return Text.say("notices.brings", {"man": man, "names": list(names)})


## A Root changes side: `change` is "stain" (a drink), "convert" (the rescue) or "turn" (Tame
## the Other). `from` is the card's name before, `to` its twin's.
static func changes(change: String, from: String, to: String) -> String:
	match change:
		"stain":
			return Text.say("notices.changes.stain", {"from": _a(from), "to": _a(to)})
		"convert":
			return Text.say("notices.changes.convert", {"name": from})
	return Text.say("notices.changes.turn", {"from": from, "to": to})


## The notice shown when a Root changes side: {title, lines}. `change` is "stain" (a drink)
## or "turn" (Tame the Other); `from` and `to` the card's name before and its twin's; the line
## before (`paper`, `ink`) moves a mark across. For a turn, `symbol` is the label of the
## symbol whose Craving was turned, `gain` the Temper it gained and `temper` what it is now.
static func changes_notice(change: String, from: String, to: String, paper: int, ink: int,
		symbol: String = "", gain: int = 0, temper: int = 0) -> Dictionary:
	if change == "turn":
		var temper_line := Text.say("notices.changes.turn.none", {"symbol": symbol})
		if gain > 0:
			temper_line = Text.say("notices.changes.turn.gain", {"symbol": symbol, "gain": gain, "temper": temper})
		return {"title": RulesConfig.HANDS.jekyll.sublimation.name, "lines": [
			Text.say("notices.changes.turn.1", {"from": from, "to": _a(to)}), temper_line,
			line_moves(paper, ink, paper + 1, ink - 1)]}
	return {"title": Text.say("notices.changes.stain.title"), "lines": [
		Text.say("notices.changes.stain.1", {"from": from, "to": _a(to)}),
		Text.say("notices.changes.stain.2"),
		line_moves(paper, ink, paper - 1, ink + 1)]}


## The notice that sums up a rescue: {title, lines}. `names` are the Roots he took (by their
## Paper names), `short` what the score lacked, and the line as it stands after (`paper`, `ink`).
static func rescued_notice(names: Array, short: int, paper: int, ink: int) -> Dictionary:
	var count := names.size()
	return {"title": Text.say("notices.rescued.title"), "lines": [
		Text.say("notices.rescued.1", {"names": list(names), "short": ArenaMomentRound.thousands(short)}),
		Text.say("notices.rescued.2"),
		line_moves(paper + count, ink - count, paper, ink)]}


## The line moving from one standing to another.
static func line_moves(paper: int, ink: int, to_paper: int, to_ink: int) -> String:
	return Text.say("notices.line.moves", {"paper": paper, "ink": ink, "to_paper": to_paper, "to_ink": to_ink})


## Names as a phrase: "a Corruption", "two Corruption", "a Piety and a Composure", "two Corruption and a Brutality".
static func list(names: Array) -> String:
	var counts := {}
	for name: String in names:
		counts[name] = counts.get(name, 0) + 1
	var parts: Array = []
	for name: String in counts:
		var n: int = counts[name]
		parts.append(_a(name) if n == 1 else Text.say("notices.count", {"n": Text.number(mini(n, 8)), "name": name}))
	return Text.list(parts)


static func _a(name: String) -> String:
	var vowel: bool = name.left(1).to_lower() in ["a", "e", "i", "o", "u"]
	return Text.say("notices.an" if vowel else "notices.a", {"name": name})


static func _first(names: Array) -> String:
	return names[0] if not names.is_empty() else ""


static func _capital(text: String) -> String:
	return text.left(1).to_upper() + text.substr(1)
