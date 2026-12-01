extends "res://tests/case.gd"
## The help book's pages: each has a heading and paragraphs from the string table, with every
## name in braces filled, no more words than a page may hold, and the book opens at the page
## that fits the moment.


func test_every_page_has_a_heading_and_words() -> void:
	var dials := RulesDials.new()
	for number in range(1, HelpPages.count() + 1):
		ok(HelpPages.title(number) != "help." + str(number) + ".title", "page %d has a heading" % number)
		var paragraphs := HelpPages.words(number, dials)
		ok(not paragraphs.is_empty(), "page %d has words" % number)
		for paragraph in paragraphs:
			ok(not paragraph.contains("{"), "page %d: every name filled in: %s" % [number, paragraph])
		ok(HelpPages.word_count(number, dials) > 0, "page %d counts its words" % number)
		ok(HelpPages.word_count(number, dials) <= HelpPages.MOST_WORDS,
				"page %d holds %d words at most" % [number, HelpPages.MOST_WORDS])


func test_the_pages_come_in_their_order() -> void:
	var pictures: Array[String] = []
	for page in HelpPages.PAGES:
		pictures.append(String(page.picture))
	eq(pictures, ["board", "round", "hands", "men", "gauges"] as Array[String], "the pages' pictures in order")


func test_the_words_read_as_they_should() -> void:
	var dials := RulesDials.new()
	eq(HelpPages.title(1), "The objective", "the first page's heading")
	eq(HelpPages.words(1, dials)[0], "You play as Jekyll, and at times as Hyde. Survive five nights.",
			"the run's length in words")
	eq(HelpPages.words(5, dials)[1].contains("+%d" % dials.craving_chips + HelpPages.NO_BREAK + "Impact"), true,
			"Craving's pay reads in Impact, on one line with its number")


func test_the_book_opens_at_the_page_for_the_moment() -> void:
	eq(HelpPages.page_for({}, true), 5, "after a gauge: Bonuses")
	eq(HelpPages.page_for({"draught": {"ok": true}}, false), 4, "a drink on offer: Jekyll and Hyde")
	eq(HelpPages.page_for({"draught": {"ok": false}}, false), 1, "else the first page")
	eq(HelpPages.page_for({"draught": {"ok": true}}, true), 5, "a gauge comes before the drink")
