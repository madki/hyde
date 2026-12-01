extends "res://tests/case.gd"
## The help book's foot: Back and Next cannot be pressed past the first or the last page, and
## the Close plate closes the book. (The tests have no running tree: the controls are pressed
## as their own code presses them.)


func test_back_and_next_are_off_past_the_ends() -> void:
	var book := HelpBook.new()
	book.open(1)
	ok(book._back.off and not book._next.off, "on the first page Back is off, Next is on")
	book.turn(1)
	ok(not book._back.off and not book._next.off, "on the second both are on")
	book.open(HelpPages.count())
	ok(not book._back.off and book._next.off, "on the last page Next is off")
	book.free()


func test_the_plate_closes_the_book() -> void:
	var book := HelpBook.new()
	var shut := [false]
	book.closed.connect(func() -> void: shut[0] = true)
	book.open(2)
	ok(book.is_open(), "the book is open")
	book._close.press()
	ok(not book.is_open() and shut[0], "Close closes it, and says so")
	book.free()
