extends "res://tests/case.gd"
## The player's Hover notes switch: while it is off, a card the pointer rests on opens no note.
## (The tests have no running tree, so the pointer is not read: the hand is asked as each frame
## asks it.)


# A hand on a page at play, nothing moving.
func _hand() -> ArenaHand:
	var page := GDScript.new()
	page.source_code = "extends Control\nfunc run() -> void:\n\tpass\nfunc is_idle() -> bool:\n\treturn true\n"
	page.reload()
	var arena := Control.new()
	arena.set_script(page)
	var hand := ArenaHand.new()
	arena.add_child(hand)
	hand._table = {"phase": "play"}
	return hand


func test_with_hover_notes_off_a_hovered_card_opens_no_note() -> void:
	var kept: bool = Settings.hover_notes
	var hand := _hand()
	var card := ArenaCard.new()
	Settings.hover_notes = true
	ok(hand._note_ok(), "with the switch on a card's note may open")
	Settings.hover_notes = false
	ok(not hand._note_ok(), "with it off none may: each frame closes one that is open")
	hand._open_note(card)
	ok(not hand._note.visible, "the card the pointer rests on opens no note")
	eq(hand._noted, null, "no card is noted")
	Settings.hover_notes = kept
	card.free()
	# The note is built when the hand enters the tree, which this one never does.
	hand._note.free()
	hand.get_parent().free()


func test_with_hover_notes_off_a_reward_card_opens_no_note() -> void:
	var kept: bool = Settings.hover_notes
	var reward := ArenaReward.new()
	Settings.hover_notes = false
	reward._open_note(0)
	ok(not reward._note.visible, "the reward's card opens no note")
	eq(reward._noted, -1, "no card is noted")
	Settings.hover_notes = kept
	reward.free()
