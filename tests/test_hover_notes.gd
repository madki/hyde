extends "res://tests/case.gd"
## The player's Hover notes switch. With it on, a card the pointer rests on opens its note, in
## the hand and in a reward; with it off, none opens. A shop's ware with the switch off opens no
## note for the pointer, but does for the keys' focus and for a press it refuses.
## (The tests have no running tree: the pointer and the focus are given as their signals give
## them, and each frame's question is asked directly.)


# A run, and a hand on a page at play that holds it, nothing moving.
func _hand(run: RulesRun) -> ArenaHand:
	var page := GDScript.new()
	page.source_code = "extends Control\nvar r: RulesRun\nfunc run() -> RulesRun:\n\treturn r\nfunc is_idle() -> bool:\n\treturn true\n"
	page.reload()
	var arena := Control.new()
	arena.set_script(page)
	arena.set("r", run)
	var hand := ArenaHand.new()
	arena.add_child(hand)
	hand._table = RulesView.table(run)
	hand._table.phase = "play"
	return hand


func test_a_hand_card_opens_its_note_only_with_hover_notes_on() -> void:
	var kept: bool = Settings.hover_notes
	var run := fresh()
	var hand := _hand(run)
	hand.add_child(hand._note)
	var table := hand._table
	hand._table = {}
	hand.show_table(table)
	var card: ArenaCard = hand._cards[0]
	Settings.hover_notes = true
	ok(hand._note_ok(), "with the switch on a card's note may open")
	hand._open_note(card)
	ok(hand._note.visible, "the card the pointer rests on opens its note")
	ok(hand._noted == card, "and it is the card noted")
	hand._close_note()
	Settings.hover_notes = false
	ok(not hand._note_ok(), "with it off none may: each frame closes one that is open")
	hand._open_note(card)
	ok(not hand._note.visible, "the card the pointer rests on opens no note")
	ok(hand._noted == null, "no card is noted")
	Settings.hover_notes = kept
	hand.get_parent().free()


func test_a_reward_card_opens_its_note_only_with_hover_notes_on() -> void:
	var kept: bool = Settings.hover_notes
	var run := fresh()
	var table := RulesView.table(run)
	var reward := ArenaReward.new()
	reward._entries = [table.hand[0]]
	reward._symbols = table.symbols
	reward._dials = run.dials
	Settings.hover_notes = true
	reward._open_note(0)
	ok(reward._note.visible, "with the switch on the reward's card opens its note")
	eq(reward._noted, 0, "and it is the card noted")
	reward._close_note()
	Settings.hover_notes = false
	reward._open_note(0)
	ok(not reward._note.visible, "with it off the reward's card opens no note")
	eq(reward._noted, -1, "no card is noted")
	Settings.hover_notes = kept
	reward.free()


func _ware(state: ShopWare.State) -> ShopWare:
	var ware := ShopWare.new()
	ware.show_service("Strike a card", "Takes one card out of the deck for good.")
	ware.set_uses(1)
	ware.set_state(state, "It costs 4 sovereigns: you hold 1.")
	return ware


# The pointer comes onto the slot and gives it the focus, as mouse_entered and grab_focus do.
# (Out of the tree the slot cannot take the focus itself: it is told it has it.)
func _point(ware: ShopWare) -> void:
	ware._pointing = true
	ware._on_focus(true)
	ware._pointing = false
	var mode := ware.focus_mode
	ware.focus_mode = Control.FOCUS_NONE
	ware._on_pointer(true)
	ware.focus_mode = mode


func test_a_ware_s_note_with_hover_notes_off() -> void:
	var kept: bool = Settings.hover_notes
	Settings.hover_notes = true
	var ware := _ware(ShopWare.State.AVAILABLE)
	_point(ware)
	ok(ware.is_lit() and ware._note.visible, "with the switch on the pointer opens the note")
	ware._on_pointer(false)
	ware._on_focus(false)
	Settings.hover_notes = false
	ok(not ware._note.visible, "nothing is lit: no note")
	_point(ware)
	ok(ware.is_lit(), "with it off the pointer still lights the slot")
	ok(not ware._note.visible, "but opens no note")
	ware._on_pointer(false)
	ware._on_focus(false)
	ware._on_focus(true)
	ok(ware.is_lit() and ware._note.visible, "the keys' focus opens the note")
	ware._on_focus(false)
	ware.free()

	var refused := _ware(ShopWare.State.TOO_DEAR)
	var said: Array = []
	refused.refused.connect(func(why: String) -> void: said.append(why))
	_point(refused)
	ok(not refused._note.visible, "a ware that cannot be taken: no note for the pointer")
	refused.take()
	eq(said, ["It costs 4 sovereigns: you hold 1."], "the press is refused")
	ok(refused._note.visible, "the refused press opens its note, so the reason is read")
	refused._on_pointer(false)
	ok(not refused._note.visible, "the pointer leaving closes it")
	refused._on_focus(false)
	Settings.hover_notes = true
	refused._on_focus(true)
	Settings.hover_notes = kept
	refused.free()
