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
		calls.append({"method": method, "url": url, "body": body, "done": done})

	func answer(status: int, text: String = "", index: int = -1) -> void:
		calls[index].done.call(status, text)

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
