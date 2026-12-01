class_name ArenaExtraViews
## Views on demand (ArenaViews): the help book (opened from the corner's Help), the notes under the
## pointer, a pile's cards on a click of it, the Hand Lens's three cards,
## and night 1's hint.


static func setup(t: ArenaTable) -> void:
	var views := ArenaViews.new()
	t.arena.add_child(views)
	views.bind(t)
