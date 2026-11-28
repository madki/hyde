class_name Text
extends RefCounted
## Every word the player reads lives in the string tables under `text/`, one CSV file for each
## part of the game, and is read by its key:
##
##   Text.say("story.night.1")
##   Text.say("rules.factor." + kind + ".name")
##   Text.say("notices.won", {"chips": 40})
##
## A key built from an id is written with a literal prefix ending in a dot, so the test of the
## tables can find it. Live values are `{name}` placeholders in the words.


## The words for `key`, with `values` filled into its `{name}` placeholders. A key with no
## words, or a placeholder left unfilled, is an error, and the key itself is returned so the
## gap shows.
static func say(key: String, values := {}) -> String:
	var words := String(TranslationServer.translate(key))
	if words == key:
		push_error("no words for the key " + key)
		return key
	if not values.is_empty():
		words = words.format(values)
	if words.contains("{"):
		push_error("a placeholder left unfilled in the key " + key)
		return key
	return words


## The names joined as a list: "a", "a and b", "a, b and c".
static func list(names: Array) -> String:
	if names.is_empty():
		return ""
	if names.size() == 1:
		return str(names[0])
	var head := PackedStringArray()
	for name: Variant in names.slice(0, names.size() - 1):
		head.append(str(name))
	return ", ".join(head) + " " + Text.say("common.and") + " " + str(names[-1])


## The number in words, "no" for 0 to "eight", and in digits above eight.
static func number(n: int) -> String:
	if n < 0 or n > 8:
		return str(n)
	return Text.say("common.number." + str(n))
