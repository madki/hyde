extends "res://tests/case.gd"
## The layer that sends how a run went (PlayData), without the network: that it does nothing
## when it is not active, and, made active with a transport of the test's own, what a new run,
## a run taken up, a rest, an end and the switch each do to the log, its file and the player's
## id.

const PLAY_DATA := preload("res://scripts/play_data.gd")
const CHANGES := "{\"id\": \"test-a\", \"changes\": {\"salt_start\": 5}, \"send\": true}"


# The test's transport: it keeps each call and answers when told.
class Wire:
	var calls: Array = []

	func send(method: String, url: String, body: String, _timeout: float, done: Callable) -> void:
		calls.append({"method": method, "url": url, "body": body, "done": done, "answered": false})

	func answer(status: int, text: String = "", index: int = -1) -> void:
		calls[index].answered = true
		calls[index].done.call(status, text)

	# Answers every log not yet answered as the server does: `rows` holds what it keeps, by
	# id. A log is kept when it is new, or is not shorter than the one kept and that one has
	# not ended; the answer is the count of moves of the one kept.
	func serve(rows: Dictionary) -> void:
		for i in calls.size():
			if calls[i].method != "PUT" or calls[i].answered:
				continue
			var sent: Dictionary = JSON.parse_string(calls[i].body)
			var row: Variant = rows.get(sent.id)
			if row == null or (int(sent.at.n) >= int(row.at.n) and row.state != "ended"):
				rows[sent.id] = sent
			answer(200, "{\"ok\": true, \"n\": %d}" % int(rows[sent.id].at.n), i)

	func count(method: String) -> int:
		var n := 0
		for c: Dictionary in calls:
			if c.method == method:
				n += 1
		return n

	# The body of the last log sent, as data.
	func last_log() -> Dictionary:
		for i in range(calls.size() - 1, -1, -1):
			if calls[i].method == "PUT":
				return JSON.parse_string(calls[i].body)
		return {}


# Runs `body` with the logs and the player's id in a folder of the test's own, the switch on
# and no run held, and puts everything back afterwards. `body` is given a layer of its own
# (not the game's), not yet open.
func _with_layer(body: Callable) -> void:
	var settings: Node = _autoload("Settings")
	var flow: Node = _autoload("SceneFlow")
	var kept_dir := RunLog.dir
	var kept_path: String = PLAY_DATA.player_path
	var kept_switch: bool = settings.send_play
	var kept_run: RulesRun = flow.run
	var root := "user://test_play_data_%d" % Time.get_ticks_usec()
	RunLog.dir = root.path_join("runlogs")
	PLAY_DATA.player_path = root.path_join("player.id")
	settings.send_play = true
	flow.run = null
	var layer: Node = PLAY_DATA.new()
	body.call(layer)
	layer.close()
	layer.free()
	PLAY_DATA.forced = false
	_clear(root)
	RunLog.dir = kept_dir
	PLAY_DATA.player_path = kept_path
	settings.send_play = kept_switch
	flow.run = kept_run


# As _with_layer, with the layer made active and opened on a transport of the test's own.
func _with_open_layer(body: Callable) -> void:
	_with_layer(func(layer: Node) -> void:
		var wire := Wire.new()
		PLAY_DATA.forced = true
		layer.open(wire.send)
		body.call(layer, wire))


func _autoload(name: String) -> Node:
	return (Engine.get_main_loop() as SceneTree).root.get_node(name)


# Sets the switch as the settings sheet would, without writing the player's settings.
func _switch(on: bool) -> void:
	var settings: Node = _autoload("Settings")
	settings.send_play = on
	settings.changed.emit()


func _clear(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for name: String in DirAccess.get_directories_at(path):
		_clear(path.path_join(name))
	for name: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(name))
	DirAccess.remove_absolute(path)


func _files(path: String) -> Array:
	return Array(DirAccess.get_files_at(path)) if DirAccess.dir_exists_absolute(path) else []


# Makes one move of a round, as a player might.
func _move(run: RulesRun) -> void:
	var ids: Array = Rules.best(run).get("ids", [])
	if not ids.is_empty():
		Rules.play(run, ids)
	elif Rules.can_pass(run).ok:
		Rules.pass_play(run)
	else:
		Rules.discard(run, run.hand.slice(0, 1))
	while run.phase == "result":
		Rules.continue_result(run)


# The run as it would be read back from its save.
func _read_back(run: RulesRun) -> RulesRun:
	return Rules.from_json(Rules.to_json(run))


func _step(layer: Node) -> void:
	layer.sender.step(PLAY_DATA._now())


func test_not_active_under_the_tests_and_every_call_does_nothing() -> void:
	_with_layer(func(layer: Node) -> void:
		ok(not PLAY_DATA.active(), "the layer is not active under the tests")
		layer.open()
		eq(layer.changes(), {}, "no rule changes")
		eq(Rules.new_run(layer.changes(), 5), Rules.new_run({}, 5), "a seed makes the run it made before")
		var run := Rules.new_run(layer.changes(), 5)
		layer.began(run)
		layer.took_up(run)
		_move(run)
		layer.rested(run)
		Rules.give_up(run)
		layer.ended(run)
		layer.title_opened()
		_switch(false)
		_switch(true)
		layer.began(null)
		layer.rested(null)
		ok(not run.heard.is_valid(), "the run is not heard")
		ok(not layer.is_processing(), "nothing is stepped")
		eq(_files(RunLog.dir), [], "no log is written")
		ok(not FileAccess.file_exists(PLAY_DATA.player_path), "no player's id is made")
		eq(layer.get_child_count(), 0, "no request is made ready"))


func test_forced_with_no_transport_nothing_leaves_the_machine() -> void:
	_with_layer(func(layer: Node) -> void:
		PLAY_DATA.forced = true
		layer.open()
		ok(PLAY_DATA.active(), "the layer is active")
		eq(layer.get_child_count(), 0, "no request is made ready")
		var run := Rules.new_run(layer.changes(), 5)
		layer.began(run)
		layer.rested(run)
		_step(layer)
		eq(_files(RunLog.dir).size(), 1, "the log is kept all the same"))


func test_a_new_run_takes_the_changes_that_have_arrived_and_its_log_begins() -> void:
	_with_open_layer(func(layer: Node, wire: Wire) -> void:
		eq(wire.count("GET"), 1, "the rule changes are asked for as the layer opens")
		ok(wire.calls[0].url.begins_with(PLAY_DATA.ENDPOINT + "/config?v="), "with the version")
		eq(layer.changes(), {}, "none before the answer")
		wire.answer(200, CHANGES)
		eq(layer.changes(), {"salt_start": 5}, "the changes that arrived")
		ok(not FileAccess.file_exists(PLAY_DATA.player_path), "no player's id before a log begins")
		var run := Rules.new_run(layer.changes(), 5)
		layer.began(run)
		eq(run.dials.salt_start, 5, "the run is made with them")
		ok(run.heard.is_valid(), "the run is heard")
		ok(PLAY_DATA._is_id(FileAccess.get_file_as_string(PLAY_DATA.player_path)), "the player's id is made: 32 hex")
		eq(_files(RunLog.dir), [], "no file before the run is at rest")
		layer.rested(run)
		eq(_files(RunLog.dir).size(), 1, "the log is kept at rest")
		_step(layer)
		eq(wire.count("PUT"), 1, "and sent at once at the first rest")
		var sent := wire.last_log()
		ok(wire.calls[-1].url == "%s/runs/%s" % [PLAY_DATA.ENDPOINT, sent.id], "to the log's own address")
		eq([sent.config, sent.changes, int(sent.seed), sent.base, sent.moves, sent.state],
				["test-a", {"salt_start": 5.0}, run.seed0, null, [], "playing"], "the log says what the run was made with")
		eq(sent.player, FileAccess.get_file_as_string(PLAY_DATA.player_path), "and who plays it")
		wire.answer(200, "{\"ok\": true, \"n\": 0}")
		_move(run)
		layer.rested(run)
		_step(layer)
		eq(wire.count("PUT"), 1, "a rest in the same phase is not sent at once")
		eq(RunLog.kept(sent.id).moves.size(), layer._log.moves.size(), "but the file holds its moves")
		ok(layer._log.moves.size() > 0, "which were heard")
		layer.sender.step(PLAY_DATA._now() + RunSender.SEND_AFTER + 1.0)
		eq(wire.count("PUT"), 2, "it is sent 20 seconds on")
		eq(wire.last_log().moves.size(), layer._log.moves.size(), "with its moves"))


func test_the_changes_of_the_log_are_those_the_run_was_made_with() -> void:
	_with_open_layer(func(layer: Node, wire: Wire) -> void:
		var run := Rules.new_run(layer.changes(), 5)
		wire.answer(200, CHANGES)
		layer.began(run)
		eq([layer._log.config, layer._log.changes], ["", {}], "changes that arrive after the run was made are not its own"))


func test_a_run_taken_up_goes_on_with_its_log_and_its_player() -> void:
	_with_open_layer(func(layer: Node, _wire: Wire) -> void:
		var run := Rules.new_run(layer.changes(), 5)
		layer.began(run)
		layer.rested(run)
		_move(run)
		layer.rested(run)
		var id: String = layer._log.id
		var player: String = layer._log.player
		var moves: int = layer._log.moves.size()
		# Another sitting: the player's id has gone meanwhile.
		DirAccess.remove_absolute(PLAY_DATA.player_path)
		PLAY_DATA.forced = true
		layer.open(Wire.new().send)
		var again := _read_back(run)
		layer.took_up(again)
		eq([layer._log.id, layer._log.player, layer._log.moves.size()], [id, player, moves], "the same log, with the player it was begun with")
		ok(again.heard.is_valid(), "the run is heard")
		ok(not FileAccess.file_exists(PLAY_DATA.player_path), "the player's id is not read or made for a log that goes on")
		_move(again)
		layer.rested(again)
		ok(RunLog.kept(id).moves.size() > moves, "and its file goes on"))


func test_a_run_taken_up_with_no_log_begins_one_from_where_it_stands() -> void:
	_with_open_layer(func(layer: Node, wire: Wire) -> void:
		var run := Rules.new_run({}, 5)
		_move(run)
		layer.took_up(run)
		ok(layer._log.base is Dictionary, "the log begins from the run as it stands")
		eq(layer._log.player, FileAccess.get_file_as_string(PLAY_DATA.player_path), "with the player's id, made now")
		layer.rested(run)
		_step(layer)
		eq(wire.count("PUT"), 1, "and is sent")
		# A run that was never begun or taken up here is given a log at its first rest.
		var other := Rules.new_run({}, 6)
		layer.rested(other)
		ok(other.heard.is_valid() and layer._log.seed == other.seed0, "a run with no log gets one at rest"))


func test_the_end_is_sent_at_once_and_once() -> void:
	_with_open_layer(func(layer: Node, wire: Wire) -> void:
		var run := Rules.new_run(layer.changes(), 5)
		layer.began(run)
		layer.rested(run)
		_step(layer)
		wire.answer(200, "{\"ok\": true, \"n\": 0}")
		Rules.give_up(run)
		while run.phase == "result":
			Rules.continue_result(run)
		eq(run.phase, "end", "the run is over")
		layer.ended(run)
		_step(layer)
		eq(wire.count("PUT"), 2, "the end is sent at once")
		eq(wire.last_log().state, "ended", "as ended")
		wire.answer(200, "{\"ok\": true, \"n\": %d}" % layer._log.at.n)
		layer.ended(run)
		_step(layer)
		eq(wire.count("PUT"), 2, "said twice, it is sent once"))


func test_the_switch_turned_off_forgets_the_logs_and_the_player() -> void:
	_with_open_layer(func(layer: Node, wire: Wire) -> void:
		var run := Rules.new_run(layer.changes(), 5)
		_autoload("SceneFlow").run = run
		layer.began(run)
		layer.rested(run)
		var player: String = layer._log.player
		_switch(false)
		ok(not run.heard.is_valid(), "the run is heard no more")
		eq(_files(RunLog.dir), [], "the logs are gone")
		ok(not FileAccess.file_exists(PLAY_DATA.player_path), "and the player's id")
		_move(run)
		layer.rested(run)
		layer.sender.step(PLAY_DATA._now() + 100.0)
		eq([wire.count("PUT"), _files(RunLog.dir)], [0, []], "nothing is sent or written while it is off")
		layer.title_opened()
		layer.sender.ask_config(PLAY_DATA._now() + 100.0)
		eq(wire.count("GET"), 2, "the rule changes are asked for all the same")
		_switch(true)
		ok(run.heard.is_valid(), "turned on in the middle of a run, the run is heard again")
		ok(layer._log.base is Dictionary, "by a log that begins from where it stands")
		ok(layer._log.player != player and PLAY_DATA._is_id(layer._log.player), "under a new id for the player")
		layer.rested(run)
		eq(_files(RunLog.dir).size(), 1, "and it is kept"))


func test_a_new_run_made_while_the_switch_is_off_has_no_log() -> void:
	_with_open_layer(func(layer: Node, wire: Wire) -> void:
		_switch(false)
		wire.answer(200, CHANGES)
		var run := Rules.new_run(layer.changes(), 5)
		layer.began(run)
		layer.rested(run)
		_step(layer)
		eq(run.dials.salt_start, 5, "the rule changes hold whatever the switch says")
		ok(not run.heard.is_valid(), "the run is not heard")
		eq([wire.count("PUT"), _files(RunLog.dir)], [0, []], "nothing is sent or written")
		ok(not FileAccess.file_exists(PLAY_DATA.player_path), "no player's id is made"))


func _leave(layer: Node, what: int = Node.NOTIFICATION_APPLICATION_FOCUS_OUT) -> void:
	layer._left_at = -INF
	layer.notification(what)


func test_a_player_leaving_sends_the_moves_not_yet_sent_at_once() -> void:
	_with_open_layer(func(layer: Node, wire: Wire) -> void:
		var rows := {}
		var run := Rules.new_run(layer.changes(), 5)
		layer.began(run)
		layer.rested(run)
		_step(layer)
		_leave(layer)
		wire.serve(rows)
		_leave(layer)
		_step(layer)
		eq(wire.count("PUT"), 1, "nothing is sent when every move is sent or on its way")
		Rules.play(run, Rules.best(run).ids)
		_leave(layer)
		eq(wire.count("PUT"), 2, "a move not yet sent goes at once when the focus is lost")
		eq([wire.last_log().moves.size(), int(wire.last_log().at.n), int(wire.last_log().at.seed)], [1, 1, run.seed], "marked where the run stands")
		ok(RulesReplay.play(wire.last_log()).ok, "and it plays again")
		eq(RunLog.kept(layer._log.id).moves.size(), 0, "the file is not written between rests")
		wire.serve(rows)
		Rules.play(run, Rules.best(run).ids)
		layer.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
		eq(wire.count("PUT"), 2, "not twice in five seconds")
		for what: int in [Node.NOTIFICATION_WM_CLOSE_REQUEST, Node.NOTIFICATION_APPLICATION_PAUSED, Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
			_leave(layer, what)
			wire.serve(rows)
			_move(run)
		eq(wire.count("PUT"), 5, "the window's focus, a pause and a close each send")
		_switch(false)
		_move(run)
		_leave(layer)
		eq(wire.count("PUT"), 5, "nothing with the switch off")
		eq(_files(RunLog.dir), [], "and no file"))
	_with_layer(func(layer: Node) -> void:
		var run := Rules.new_run({}, 5)
		layer.began(run)
		_leave(layer)
		ok(not run.heard.is_valid() and _files(RunLog.dir).is_empty(), "nothing when the layer is not active"))


# A sitting that ends with moves sent past the save: the log, its save as text, and what the
# server keeps.
func _sitting_cut_short(layer: Node, wire: Wire, rows: Dictionary) -> Dictionary:
	var run := Rules.new_run(layer.changes(), 5)
	layer.began(run)
	layer.rested(run)
	_step(layer)
	wire.serve(rows)
	Rules.play(run, Rules.best(run).ids)
	layer.rested(run)
	var save := Rules.to_json(run)
	Rules.discard(run, run.hand.slice(0, 2))
	Rules.discard(run, run.hand.slice(0, 2))
	_leave(layer)
	wire.serve(rows)
	var id: String = layer._log.id
	eq([int(rows[id].at.n), RunLog.kept(id).moves.size()], [3, 1], "the server holds three moves, the save's log one")
	return {"id": id, "player": layer._log.player, "save": save}


func test_a_run_taken_up_behind_the_server_and_played_another_way_follows_under_a_new_log() -> void:
	_with_open_layer(func(layer: Node, wire: Wire) -> void:
		var rows := {}
		var first := _sitting_cut_short(layer, wire, rows)
		# The next sitting, from the save.
		var again := Wire.new()
		layer.open(again.send)
		var run := Rules.from_json(first.save)
		layer.took_up(run)
		layer.rested(run)
		_step(layer)
		eq([layer._log.id, again.last_log().moves.size()], [first.id, 1], "the same log is sent, as long as the save")
		again.serve(rows)
		eq(int(rows[first.id].at.n), 3, "the server keeps the longer one")
		# Another way than before, and at rest still shorter than what the server holds.
		Rules.discard(run, run.hand.slice(3, 4))
		layer.rested(run)
		_step(layer)
		again.serve(rows)
		var id: String = layer._log.id
		ok(id != first.id and rows.has(id), "a new log is sent")
		eq([rows[id].after, rows[id].player, rows[id].base is Dictionary], [first.id, first.player, true], "that follows the old one from where the run stands, with the same player")
		ok(not FileAccess.file_exists(RunLog.dir.path_join(first.id + ".json")), "the old log's file is gone")
		_move(run)
		layer.rested(run)
		layer.sender.step(PLAY_DATA._now() + RunSender.SEND_AFTER + 1.0)
		again.serve(rows)
		ok(int(rows[id].at.n) > 0 and int(rows[id].at.seed) == run.seed, "the server has the run as it stands")
		ok(RulesReplay.play(rows[id]).ok, "in a log that plays again")
		ok(RulesReplay.play(rows[first.id]).ok, "and the old one plays again to where it was left"))


func test_a_run_taken_up_behind_the_server_that_catches_up_goes_on_under_its_log() -> void:
	_with_open_layer(func(layer: Node, wire: Wire) -> void:
		var rows := {}
		var first := _sitting_cut_short(layer, wire, rows)
		var again := Wire.new()
		layer.open(again.send)
		var run := Rules.from_json(first.save)
		layer.took_up(run)
		layer.rested(run)
		# Two moves in the place of the two the server holds, made before the next rest.
		_move(run)
		_move(run)
		_step(layer)
		again.serve(rows)
		layer.rested(run)
		layer.sender.step(PLAY_DATA._now() + RunSender.SEND_AFTER + 1.0)
		again.serve(rows)
		eq(layer._log.id, first.id, "the same log goes on")
		ok(int(rows[first.id].at.seed) == run.seed and int(rows[first.id].at.n) >= 3, "the server takes it in place of the one it held")
		ok(RulesReplay.play(rows[first.id]).ok, "and it plays again"))


# The next sitting: the layer's sender and log are dropped and made again, as the game
# starting does, and the sender is given time to go through the kept logs.
func _next_sitting(layer: Node, rows: Dictionary) -> Wire:
	var wire := Wire.new()
	layer.open(wire.send)
	for i in 5:
		layer.sender.step(PLAY_DATA._now() + i)
		wire.serve(rows)
	return wire


func test_a_run_taken_up_in_a_new_sitting_goes_on_under_its_log() -> void:
	# The log's file as the first sitting left it: confirmed after it was last written, or
	# written again since with what was confirmed.
	for written_since: bool in [false, true]:
		_with_open_layer(func(layer: Node, wire: Wire) -> void:
			var rows := {}
			var label := "confirmed and written" if written_since else "confirmed, not written since"
			var run := Rules.new_run(layer.changes(), 5)
			layer.began(run)
			layer.rested(run)
			_step(layer)
			wire.serve(rows)
			var id: String = layer._log.id
			if written_since:
				layer._log.keep()
			var save := Rules.to_json(run)
			var again := _next_sitting(layer, rows)
			ok(FileAccess.file_exists(RunLog.dir.path_join(id + ".json")), "%s: the kept run's log is still there" % label)
			var taken := Rules.from_json(save)
			layer.took_up(taken)
			eq([layer._log.id, layer._log.base == null], [id, true], "%s: the run goes on under its log" % label)
			layer.rested(taken)
			_move(taken)
			layer.rested(taken)
			layer.sender.step(PLAY_DATA._now() + 60.0)
			again.serve(rows)
			eq(rows.size(), 1, "%s: the server holds one log" % label)
			ok(int(rows[id].at.n) > 0 and int(rows[id].at.seed) == taken.seed, "%s: with the move of the second sitting" % label)
			ok(RulesReplay.play(rows[id]).ok, "%s: and it plays again" % label))


func test_a_new_run_clears_the_confirmed_logs_of_the_runs_before_it() -> void:
	_with_open_layer(func(layer: Node, wire: Wire) -> void:
		var rows := {}
		var first := Rules.new_run(layer.changes(), 5)
		layer.began(first)
		layer.rested(first)
		_step(layer)
		wire.serve(rows)
		layer._log.keep()
		var first_id: String = layer._log.id
		var second := Rules.new_run(layer.changes(), 6)
		layer.began(second)
		ok(not FileAccess.file_exists(RunLog.dir.path_join(first_id + ".json")), "the log of the run before, confirmed, is gone")
		layer.rested(second)
		var second_id: String = layer._log.id
		var third := Rules.new_run(layer.changes(), 7)
		layer.began(third)
		ok(FileAccess.file_exists(RunLog.dir.path_join(second_id + ".json")), "one not yet confirmed stays to be sent"))
