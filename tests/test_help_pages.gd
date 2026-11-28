extends "res://tests/case.gd"
## The help book's pages: each has a heading and paragraphs from the string table, with every
## name in braces filled.


func test_every_page_has_a_heading_and_words() -> void:
	var dials := RulesDials.new()
	for number in range(1, HelpPages.count() + 1):
		ok(HelpPages.title(number) != "help." + str(number) + ".title", "page %d has a heading" % number)
		var paragraphs := HelpPages.words(number, dials)
		ok(not paragraphs.is_empty(), "page %d has words" % number)
		for paragraph in paragraphs:
			ok(not paragraph.contains("{"), "page %d: every name filled in: %s" % [number, paragraph])
		ok(HelpPages.word_count(number, dials) > 0, "page %d counts its words" % number)


func test_the_words_read_as_they_did() -> void:
	var dials := RulesDials.new()
	eq(HelpPages.title(1), "A round", "the first page's heading")
	eq(HelpPages.words(1, dials)[3], "A run is five nights of three rounds each.", "the run's length in words")
	eq(HelpPages.words(4, dials)[0].contains("+%d chips." % dials.craving_chips), true,
			"a number stays on one line with what it counts")
