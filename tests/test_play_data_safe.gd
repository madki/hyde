extends "res://tests/case.gd"
## The layer that sends how a run went and takes rule changes from the server (PlayData,
## RunSender, RunLog, RemoteDials), held against the two things it must never touch: play, and
## taking a kept run up again. Whole runs are made as the screens make them (a save and a word
## to the layer at every rest, the sender stepped after every move) under servers that do not
## answer, answer wrongly or answer late, with the logs' folder in every bad state, with the
## calls in the wrong order, and with the game closed and opened in between. Each time the run
## and its save must be what they are without the layer.
##
## Nothing here asks the network or touches the player's own files: the transport is the
## test's, and the save, the logs and the player's id are under a folder of the test's own.

const PLAY_DATA := preload("res://scripts/play_data.gd")
# The sim's player and the seed of the run most of the tests play: it has rounds, results, an
# alley and a laboratory.
const SIM := "persona"
const LONG := 11
# A short run, for the tests that print a warning at every rest.
const SHORT_SIM := "greedy"
const SHORT := 3
# The version the logs of _old_logs say they were made by.
const OLD := "0.0.0+old"
const NO_CHANGES := "{\"id\": \"\", \"changes\": {}, \"send\": true}"


# Hears a run's moves, for the run every other is held against.
class Ear:
	var moves: Array = []

	func hear(entry: Variant) -> void:
		moves.append(entry)


# The test's transport, and its clock. `how` says what the server does:
#   "never"  no answer            "late"   no answer until `flush`
#   "serve"  as the server does   "fixed"  `status` and `text` to every request
#   "ahead"  every log confirmed with more moves than it has
#   "types"  answers that are not a status and a text
# With `at_once` the answer comes inside the call that asks; otherwise at the next `pump`.
class Wire:
	var how := "serve"
	var status := 200
	var text := ""
	var config := "{\"id\": \"\", \"changes\": {}, \"send\": true}"
	var at_once := false
	var twice := false
	var calls: Array = []
	# What the server keeps, by the log's id.
	var rows := {}
	# Answers nobody was left to hear.
	var dropped := 0
	# The time the sender is told, and the seconds each frame adds to it.
	var clock := Time.get_ticks_msec() / 1000.0
	var tick := 7.0

	func send(method: String, url: String, body: String, _timeout: float, done: Callable) -> void:
		var asked := {"method": method, "url": url, "body": body, "done": done, "answered": false}
		calls.append(asked)
		if at_once and how != "never" and how != "late":
			_answer(asked)

	func pump() -> void:
		if how == "never" or how == "late":
			return
		for asked: Dictionary in calls:
			if not asked.answered:
				_answer(asked)

	func flush(as_how: String = "serve") -> void:
		how = as_how
		pump()

	func _answer(asked: Dictionary) -> void:
		asked.answered = true
		for i in (2 if twice else 1):
			var done: Callable = asked.done
			if not done.is_valid():
				dropped += 1
				return
			if how == "fixed":
				done.call(status, text)
			elif how == "types":
				done.call([null, "200", NAN, {}, 200][calls.size() % 5], [null, 7, [], {"ok": true}, PackedByteArray([1])][calls.size() % 5])
			elif asked.method == "GET":
				done.call(200, config)
			elif how == "ahead":
				done.call(200, "{\"ok\": true, \"n\": 999999}")
			else:
				var sent: Dictionary = JSON.parse_string(asked.body)
				var row: Variant = rows.get(sent.id)
				if row == null or (int(sent.at.n) >= int(row.at.n) and row.state != "ended"):
					rows[sent.id] = sent
				done.call(200, "{\"ok\": true, \"n\": %d}" % int(rows[sent.id].at.n))

	func count(method: String) -> int:
		var n := 0
		for asked: Dictionary in calls:
			if asked.method == method:
				n += 1
		return n


# A run on the table, made as the screens make it: after every move the run is kept and the
# layer told when it is at rest, the save cleared and the layer told when it has ended, and
# the sender stepped, seven seconds on (the wire's `tick`), so that a run sees every wait
# and every timeout the sender has. With no layer it is the game without one.
class Table:
	var run: RulesRun
	var layer: Node
	var wire: Wire
	# How many moves of the run have been made.
	var made := 0
	var was := ""
	# The save's text at each rest, the count of moves then, and the round's target.
	var saves: Array = []
	var rest_at: Array = []
	var rest_phase: Array = []
	var targets: Array = []
	var refused := false
	# Called with the table after each move, before the run is kept; and after it.
	var each := Callable()
	var after := Callable()
	# Microseconds spent in the layer's calls.
	var spent := 0

	func _init(of: RulesRun, with: Node = null, by: Wire = null) -> void:
		run = of
		layer = with
		wire = by

	func settle() -> void:
		var phase := run.phase
		var t0 := 0
		if phase == "end":
			RunSave.clear()
			if layer != null:
				t0 = Time.get_ticks_usec()
				# The ending screen says it, and the table.
				layer.ended(run)
				layer.ended(run)
				spent += Time.get_ticks_usec() - t0
		elif phase == "play" or (phase != was and RunSave.KEPT_PHASES.has(phase)):
			RunSave.keep(run, ["a.line"])
			saves.append(FileAccess.get_file_as_string(RunSave.path))
			rest_at.append(made)
			rest_phase.append(phase)
			if phase == "play":
				targets.append(Rules.target(run))
			if layer != null:
				t0 = Time.get_ticks_usec()
				layer.rested(run)
				spent += Time.get_ticks_usec() - t0
		was = phase
		if layer != null and wire != null:
			wire.clock += wire.tick
			t0 = Time.get_ticks_usec()
			layer.sender.step(wire.clock)
			spent += Time.get_ticks_usec() - t0
			wire.pump()

	func _moved() -> void:
		if each.is_valid():
			each.call(self)
		settle()
		if after.is_valid():
			after.call(self)

	# Plays the run to its end with a sim's player.
	func play_sim(spec: String, seed_value: int) -> void:
		var player := SimPlayer.make(spec)
		player.begin(run, seed_value)
		for i in 6000:
			if run.phase == "end":
				return
			if run.phase != "play":
				player.between(run)
			elif not SimMoves.apply(run, player.choose(run)).get("ok", false):
				refused = true
				return
			_moved()
		refused = true

	# Makes the run's moves from where it stands up to move `upto`, or all of them.
	func play_moves(moves: Array, upto: int = -1) -> void:
		var end := moves.size() if upto < 0 else mini(upto, moves.size())
		while made < end:
			if not RulesReplay.step(run, moves[made]):
				refused = true
				return
			made += 1
			_moved()


var _held: Array = []
var _root := ""
var _layers: Array = []
var _refs := {}


# ---------- the folder, the layer and the runs ----------

# Points the save, the logs and the player's id at a folder of the test's own, with the
# switch on and no run held. `_close_folder` puts everything back.
func _open_folder() -> void:
	var settings := _autoload("Settings")
	var flow := _autoload("SceneFlow")
	_held = [RunLog.dir, PLAY_DATA.player_path, RunSave.path, settings.send_play, flow.run]
	_root = "user://test_play_data_safe_%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(_root)
	RunLog.dir = _root.path_join("runlogs")
	PLAY_DATA.player_path = _root.path_join("player.id")
	RunSave.path = _root.path_join("run.json")
	settings.send_play = true
	flow.run = null


func _close_folder() -> void:
	for layer: Variant in _layers:
		if is_instance_valid(layer):
			layer.close()
			layer.free()
	_layers.clear()
	PLAY_DATA.forced = false
	_clear(_root)
	RunLog.dir = _held[0]
	PLAY_DATA.player_path = _held[1]
	RunSave.path = _held[2]
	_autoload("Settings").send_play = _held[3]
	_autoload("SceneFlow").run = _held[4]


func _autoload(name: String) -> Node:
	return (Engine.get_main_loop() as SceneTree).root.get_node(name)


# A layer of the test's own (not the game's), made active and opened on the wire.
func _layer(wire: Wire, force: bool = true) -> Node:
	PLAY_DATA.forced = force
	var layer: Node = PLAY_DATA.new()
	layer.open(wire.send)
	_layers.append(layer)
	return layer


# The game is closed: the layer and all it held are gone, with no word of farewell.
func _gone(layer: Node) -> void:
	_layers.erase(layer)
	layer.free()
	_autoload("SceneFlow").run = null


# Sets the switch as the settings sheet would, without writing the player's settings.
func _switch(on: bool) -> void:
	var settings := _autoload("Settings")
	settings.send_play = on
	settings.changed.emit()


func _clear(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
		return
	for name: String in DirAccess.get_directories_at(path):
		_clear(path.path_join(name))
	for name: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(name))
	DirAccess.remove_absolute(path)


# Every file under a folder, as paths from it.
func _tree(path: String, under: String = "") -> Array:
	var names: Array = []
	if not DirAccess.dir_exists_absolute(path):
		return names
	for name: String in DirAccess.get_files_at(path):
		names.append(under + name)
	for name: String in DirAccess.get_directories_at(path):
		names.append_array(_tree(path.path_join(name), under + name + "/"))
	names.sort()
	return names


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _write_bytes(path: String, bytes: PackedByteArray) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()


func _log_path(id: String) -> String:
	return RunLog.dir.path_join(id + ".json")


func _config(changes: Dictionary, id: String = "test", send: bool = true) -> String:
	return JSON.stringify({"id": id, "changes": changes, "send": send})


# The run every other is held against: played with no layer by a sim's player, and again move
# by move with no listener at all. {seed, changes, moves, end, sim_saves, saves, rest_at,
# rest_phase, targets}: its moves, the run at its end as data, its save's text at each rest
# (as the sim played it, and move by move), the count of moves at each rest and the phase
# there, and the target of each rest in a round. Call it with the folder open.
func _ref(seed_value: int = LONG, changes: Dictionary = {}, spec: String = SIM) -> Dictionary:
	var key := "%s %d %s" % [spec, seed_value, JSON.stringify(changes)]
	if not _refs.has(key):
		var run := Rules.new_run(changes, seed_value)
		var ear := Ear.new()
		run.heard = ear.hear
		var table := Table.new(run)
		table.settle()
		table.play_sim(spec, seed_value)
		ok(run.phase == "end" and not table.refused, "%s: the run is played to its end" % key)
		var dry := Table.new(Rules.new_run(changes, seed_value))
		dry.settle()
		dry.play_moves(ear.moves)
		eq(dry.run.to_dict(), run.to_dict(), "%s: made again move by move, it is the same run" % key)
		_refs[key] = {
			"seed": seed_value, "changes": changes, "moves": ear.moves, "end": run.to_dict(),
			"sim_saves": table.saves, "saves": dry.saves, "rest_at": dry.rest_at,
			"rest_phase": dry.rest_phase, "targets": dry.targets,
		}
	return _refs[key]


# The run of `ref` after `n` moves, as data.
func _stood(ref: Dictionary, n: int) -> Dictionary:
	var run := Rules.new_run(ref.changes, ref.seed)
	for i in n:
		RulesReplay.step(run, ref.moves[i])
	return run.to_dict()


# A new run begun as the table begins one, at its first rest.
func _begin(layer: Node, wire: Wire, seed_value: int) -> Table:
	RunSave.clear()
	var run := Rules.new_run(layer.changes(), seed_value)
	layer.began(run)
	_autoload("SceneFlow").run = run
	var table := Table.new(run, layer, wire)
	table.settle()
	return table


# The kept run taken up as the title takes it up, at its first rest. Null when no run is read.
func _take_up(layer: Node, wire: Wire, moves_made: int) -> Table:
	var kept := RunSave.read()
	if kept.is_empty():
		return null
	var run: RulesRun = kept.run
	_autoload("SceneFlow").run = run
	layer.took_up(run)
	var table := Table.new(run, layer, wire)
	table.made = moves_made
	table.settle()
	return table


# Frames pass with nothing played.
func _frames(layer: Node, wire: Wire, count: int = 40) -> void:
	for i in count:
		wire.clock += wire.tick
		layer.sender.step(wire.clock)
		wire.pump()


# The player leaves: the window loses its focus, with the five seconds between two such
# sends taken as passed.
func _leave(layer: Node, what: int = Node.NOTIFICATION_APPLICATION_FOCUS_OUT) -> void:
	layer._left_at = -INF
	layer.notification(what)


# A log the server holds, played again as far as it says the run stood: RulesReplay's answer.
# (The logs _old_logs makes are of no run that was played, and count as played.)
func _plays_again(row: Dictionary) -> Dictionary:
	if row.version == OLD:
		return {"run": null, "n": 0, "ok": true, "why": ""}
	var record := row.duplicate(true)
	record.moves = record.moves.slice(0, int(record.at.n))
	return RulesReplay.play(record)


# Old logs in the folder: each of another run, not confirmed, with `moves` moves.
func _old_logs(count: int, moves: int = 30) -> void:
	for i in count:
		var run := Rules.new_run({}, 5000 + i)
		var record := RunLog.begin(run, "0123456789abcdef0123456789abcdef", OLD)
		run.heard = Callable()
		for m in moves:
			record.hear(["play", [10, 11, 12, 13, 14]])
		record.mark(run, 60)
		record.keep()


# Files that are not logs, under names a log could have and names it could not.
func _rubbish() -> void:
	_write(_log_path("00000000000000000000000000000001"), "not a log at all")
	_write(_log_path("00000000000000000000000000000002"), "{\"v\": 1, \"id\": \"00000000000000000000000000000002\", \"moves\": 7}")
	_write(_log_path("00000000000000000000000000000003"), "x".repeat(300000))
	_write(_log_path("00000000000000000000000000000004"), "[".repeat(150000))
	_write(_log_path("00000000000000000000000000000005"), "")
	_write_bytes(_log_path("00000000000000000000000000000006"), PackedByteArray([255, 254, 0, 123, 34, 0, 200, 128, 10]))
	_write(_log_path("00000000000000000000000000000007"), "{\"v\": 1e999, \"id\": null, \"at\": {\"n\": -5}, \"moves\": [[[[]]]], \"seed\": 1e400}")
	_write(RunLog.dir.path_join("stray.json.new"), "{")
	_write(RunLog.dir.path_join("notes.txt"), "a file of another kind")
	DirAccess.make_dir_recursive_absolute(_log_path("00000000000000000000000000000008"))


# ---------- play ----------

# What the server does, for the whole-run tests: [label, how, status, text, at_once, twice].
func _servers() -> Array:
	return [
		["never answers", "never", 0, "", false, false],
		["answers 500", "fixed", 500, "down", false, false],
		["answers status 0", "fixed", 0, "", false, false],
		["answers 200 with rubbish", "fixed", 200, "<html>not json", false, false],
		["answers 200 with a megabyte", "fixed", 200, "x".repeat(1 << 20), false, false],
		["answers 400", "fixed", 400, "{}", false, false],
		["answers after the run has ended", "late", 0, "", false, false],
	]


func _more_servers() -> Array:
	return [
		["serves as it should", "serve", 0, "", false, false],
		["serves inside the call that asks", "serve", 0, "", true, false],
		["answers everything twice", "serve", 0, "", false, true],
		["answers twice inside the call", "serve", 0, "", true, true],
		["refuses inside the call", "fixed", 400, "", true, false],
		["answers 500 inside the call", "fixed", 500, "", true, false],
		["answers 404", "fixed", 404, "", false, false],
		["answers 429", "fixed", 429, "", false, false],
		["answers 200 with a megabyte of JSON", "fixed", 200, "{\"ok\": true, \"n\": 1, \"pad\": \"%s\"}" % "x".repeat(1 << 20), false, false],
		["confirms no move, ever", "fixed", 200, "{\"ok\": true, \"n\": 0}", false, false],
		["confirms more moves than there are", "ahead", 0, "", false, false],
		["confirms more moves than there are, inside the call", "ahead", 0, "", true, false],
		["answers with what is not a status or a text", "types", 0, "", false, false],
		["asks for no logs", "fixed", 200, "{\"id\": \"stop\", \"changes\": {}, \"send\": false}", false, false],
	]


func _wire(server: Array) -> Wire:
	var wire := Wire.new()
	wire.how = server[1]
	wire.status = server[2]
	wire.text = server[3]
	wire.at_once = server[4]
	wire.twice = server[5]
	return wire


# Play: a whole run by a sim's player, heard by a log and the sender stepped between moves,
# ends as the same seed does with no layer, whatever the server does.
func test_a_whole_run_by_a_sim_ends_the_same_whatever_the_server_does() -> void:
	for server: Array in _servers():
		for played: Array in [[SIM, LONG], [SHORT_SIM, SHORT]]:
			_open_folder()
			var label := "%s, seed %d, a server that %s" % [played[0], played[1], server[0]]
			var ref := _ref(played[1], {}, played[0])
			var wire := _wire(server)
			var layer := _layer(wire)
			RunSave.clear()
			var run := Rules.new_run(layer.changes(), played[1])
			layer.began(run)
			var table := Table.new(run, layer, wire)
			table.settle()
			table.play_sim(played[0], played[1])
			ok(not table.refused and run.phase == "end", "%s: the run is played to its end" % label)
			eq(run.to_dict(), ref.end, "%s: the run ends the same all the way down" % label)
			ok(table.saves == ref.sim_saves, "%s: and its save was the same text at each of %d rests" % [label, ref.sim_saves.size()])
			ok(wire.count("PUT") > 0 and layer._log != null, "%s: a log was sent" % label)
			if server[2] == 400:
				ok(layer._log.dead and _tree(RunLog.dir).is_empty(), "%s: the log the server refused is done with, and its file gone" % label)
			else:
				eq(layer._log.moves.size(), ref.moves.size(), "%s: the log heard every move" % label)
			# The run is over: the server wakes, and frames go by.
			if server[1] == "late":
				wire.flush()
			_frames(layer, wire)
			eq(run.to_dict(), ref.end, "%s: nothing that comes after the end touches the run" % label)
			ok(not FileAccess.file_exists(RunSave.path), "%s: and no save is left of a run that ended" % label)
			_close_folder()


# The same, move by move, under servers that are worse, with the player leaving at every move.
func test_a_whole_run_ends_the_same_under_worse_servers_and_a_player_who_keeps_leaving() -> void:
	var plain := _servers()
	for server: Array in plain + _more_servers():
		# The first seven were played with nobody leaving by the test above.
		for leaving: bool in ([true] if plain.has(server) else [false, true]):
			_open_folder()
			var label := "a server that %s%s" % [server[0], ", the player leaving at every move" if leaving else ""]
			var ref := _ref()
			var wire := _wire(server)
			var layer := _layer(wire)
			var table := _begin(layer, wire, ref.seed)
			if leaving:
				var kinds := [Node.NOTIFICATION_APPLICATION_FOCUS_OUT, Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT, Node.NOTIFICATION_APPLICATION_PAUSED, Node.NOTIFICATION_WM_CLOSE_REQUEST]
				table.each = func(t: Table) -> void:
					_leave(layer, kinds[t.made % 4])
					wire.pump()
				table.after = func(t: Table) -> void:
					_leave(layer, kinds[(t.made + 1) % 4])
			table.play_moves(ref.moves)
			ok(not table.refused, "%s: every move is made" % label)
			eq(table.run.to_dict(), ref.end, "%s: the run ends the same" % label)
			ok(table.saves == ref.saves, "%s: with the same save at every rest" % label)
			if server[1] == "late":
				wire.flush()
			_frames(layer, wire)
			_leave(layer)
			eq(table.run.to_dict(), ref.end, "%s: and is not touched after its end" % label)
			# Whatever the server took, it can play again.
			for id: String in wire.rows:
				ok(_plays_again(wire.rows[id]).ok, "%s: the log the server holds plays again" % label)
			_close_folder()


# Play: where the layer is not active, and with the switch off, nothing is asked of the
# transport and no file is made, across a whole run. (The address cannot be emptied and the
# bench cannot be named from inside a test: both come to `active()` saying no, which is what
# the first part plays under. The address emptied on the sender is the third part.)
func test_nothing_is_asked_or_written_when_the_layer_is_not_active_or_the_switch_is_off() -> void:
	_open_folder()
	var ref := _ref()
	var wire := Wire.new()
	var layer := _layer(wire, false)
	ok(not PLAY_DATA.active(), "the layer is not active")
	var table := _begin(layer, wire, ref.seed)
	table.each = func(_t: Table) -> void:
		_leave(layer)
		layer.title_opened()
	table.play_moves(ref.moves)
	_frames(layer, wire)
	eq(table.run.to_dict(), ref.end, "not active: the run ends the same")
	eq(wire.calls.size(), 0, "not active: the transport is never called")
	eq(_tree(_root), [], "not active: no file is made, and the save is gone with the run's end")
	ok(not table.run.heard.is_valid(), "not active: the run is not heard")
	_close_folder()

	# The switch off from the start: the rule changes are asked for, and nothing else.
	_open_folder()
	_autoload("Settings").send_play = false
	wire = Wire.new()
	layer = _layer(wire)
	table = _begin(layer, wire, ref.seed)
	table.each = func(_t: Table) -> void:
		_leave(layer)
		layer.title_opened()
	table.play_moves(ref.moves)
	_frames(layer, wire)
	eq(table.run.to_dict(), ref.end, "the switch off: the run ends the same")
	eq(wire.count("PUT"), 0, "the switch off: no log is sent")
	ok(wire.count("GET") > 0, "the switch off: the rule changes are asked for all the same")
	for asked: Dictionary in wire.calls:
		ok(asked.body == "" and asked.url.get_slice("?", 1).begins_with("v=") and not asked.url.contains("&"), "the switch off: the question carries the version and nothing else")
	eq(_tree(_root), [], "the switch off: no file is made, not a log and not the player's id")
	ok(not table.run.heard.is_valid(), "the switch off: the run is not heard")
	_close_folder()

	# No address: the sender calls nothing.
	_open_folder()
	wire = Wire.new()
	layer = _layer(wire)
	var asked_before := wire.calls.size()
	layer.sender.endpoint = ""
	table = _begin(layer, wire, ref.seed)
	table.play_moves(ref.moves)
	layer.title_opened()
	_frames(layer, wire)
	eq(table.run.to_dict(), ref.end, "no address: the run ends the same")
	eq(wire.calls.size(), asked_before, "no address: the transport is not called again")
	_close_folder()


# Play: a new run does not wait for the rule changes, and those that arrive during a run
# are not that run's.
func test_a_new_run_does_not_wait_for_the_rule_changes_and_keeps_the_numbers_it_began_with() -> void:
	_open_folder()
	var ref := _ref()
	var own := RulesDials.new().to_dict()
	var wire := Wire.new()
	wire.how = "late"
	# A slow answer, inside the time the question is given: the run's first moves take a second.
	wire.tick = 0.2
	wire.config = _config({"target_scale": 0.9, "salt_start": 5})
	var layer := _layer(wire)
	eq(wire.count("GET"), 1, "the rule changes are asked for")
	var given: Variant = layer.changes()
	ok(given is Dictionary and given.is_empty(), "with no answer yet, the changes are none, given in the same call")
	var table := _begin(layer, wire, ref.seed)
	eq(table.run.dials.to_dict(), own, "the run is made at once, with the game's own numbers")
	table.play_moves(ref.moves, ref.rest_at[4])
	wire.flush()
	eq(layer.changes(), {"target_scale": 0.9, "salt_start": 5}, "the answer arrives during the run")
	eq(table.run.dials.to_dict(), own, "and does not change the run's numbers")
	table.play_moves(ref.moves)
	eq(table.run.to_dict(), ref.end, "the run ends as it would have")
	eq([layer._log.config, layer._log.changes], ["", {}], "and its log says it was made with none")
	var next := _begin(layer, wire, 5)
	eq([next.run.dials.target_scale, next.run.dials.salt_start, next.run.salt], [0.9, 5, 5], "the next new run has them")
	_close_folder()


# The texts the game must not take as rule changes.
func _wrong_configs() -> Dictionary:
	var wrong := {
		"an empty text": "",
		"a page of an error": "<html><body>502 Bad Gateway</body></html>",
		"a text cut short": "{\"id\": \"a\", \"changes\": {\"salt_start\": 5",
		"a list": "[{\"id\": \"a\", \"changes\": {\"salt_start\": 5}}]",
		"a number": "7",
		"null": "null",
		"no id": "{\"changes\": {\"salt_start\": 5}}",
		"an id that is a number": "{\"id\": 7, \"changes\": {\"salt_start\": 5}}",
		"an id of 41 characters": _config({"salt_start": 5}, "x".repeat(41)),
		"no changes": "{\"id\": \"a\"}",
		"changes that are a list": "{\"id\": \"a\", \"changes\": [[\"salt_start\", 5]]}",
		"changes that are a text": "{\"id\": \"a\", \"changes\": \"salt_start=5\"}",
		"an unknown name": _config({"salt_start": 5, "no_such_number": 1}),
		"a number of the rules the server may not change": _config({"plays": 9}),
		"another": _config({"restraint_limit": 0}),
		"a name that is a property of every object": _config({"script": 1}),
		"a value that is a text": _config({"salt_start": "5"}),
		"a value that is true": _config({"salt_start": true}),
		"a value that is null": _config({"salt_start": null}),
		"a value that is a list": _config({"salt_start": [5]}),
		"a value that is a dictionary": _config({"target_scale": {"x": 1}}),
		"a fraction for a whole number": _config({"salt_start": 2.5}),
		"a value too great to be a number": "{\"id\": \"a\", \"changes\": {\"target_scale\": 1e999}}",
		"a value that is not a number at all": "{\"id\": \"a\", \"changes\": {\"target_scale\": NaN}}",
		"one wrong among the good": _config({"target_scale": 0.9, "salt_price": 9, "salt_rise": 1}),
		"a text of 5000 characters": _config({"target_scale": 0.9}) + " ".repeat(5000),
		"a megabyte": "{\"id\": \"a\", \"changes\": {\"target_scale\": 0.9}, \"pad\": \"%s\"}" % "x".repeat(1 << 20),
		"brackets a thousand deep": "[".repeat(1000),
		"a text with a nought in it": "{\"id\": \"a\", \"changes\": {\"salt_start\": 5}}".insert(5, char(0)),
	}
	for name: String in RemoteDials.LIMITS:
		var limits: Array = RemoteDials.LIMITS[name]
		var by: float = 1.0 if limits[0] is int else 0.01
		wrong["%s under its least" % name] = _config({name: limits[0] - by})
		wrong["%s over its most" % name] = _config({name: limits[1] + by})
		wrong["%s far below nothing" % name] = _config({name: -1.0e18})
	return wrong


# Play: each wrong answer to the question for the rule changes leaves the next new run the
# game's own numbers.
func test_every_wrong_config_leaves_the_next_new_run_the_games_own_numbers() -> void:
	_open_folder()
	var plain := Rules.new_run({}, SHORT)
	var wrong := _wrong_configs()
	for label: String in wrong:
		for at_once: bool in [false, true]:
			var wire := Wire.new()
			wire.how = "fixed"
			wire.text = wrong[label]
			wire.at_once = at_once
			var layer := _layer(wire)
			wire.pump()
			eq(layer.changes(), {}, "%s: no changes are given" % label)
			var table := _begin(layer, wire, SHORT)
			ok(table.run != null and table.run.phase == "play", "%s: a run begins" % label)
			eq(table.run.to_dict(), plain.to_dict(), "%s: and it is the run of the game's own numbers" % label)
			_gone(layer)
	# Answers that are no text, and good texts under a status that is not 200.
	for answer: Array in [[200, null], [200, 7], [200, ["x"]], [200, {"id": "a", "changes": {"salt_start": 5}}], [0, _config({"salt_start": 5})], [500, _config({"salt_start": 5})], [404, _config({"salt_start": 5})], [301, _config({"salt_start": 5})], ["200", _config({"salt_start": 5})], [null, _config({"salt_start": 5})]]:
		var wire := Wire.new()
		wire.how = "late"
		var layer := _layer(wire)
		wire.calls[0].done.call(answer[0], answer[1])
		var label := "an answer of %s with %s" % [str(answer[0]), str(answer[1]).left(30)]
		eq(layer.changes(), {}, "%s: no changes are given" % label)
		eq(Rules.new_run(layer.changes(), SHORT).to_dict(), plain.to_dict(), "%s: the next new run is the game's own" % label)
		_gone(layer)
	_close_folder()


# Any answer the game does take makes a run that can be played to its end: every number at
# its least, every number at its most, and the two mixed.
func test_every_config_the_game_takes_makes_a_run_that_plays_to_its_end() -> void:
	var sets: Array = [{}, {}, {}, {}]
	var i := 0
	for name: String in RemoteDials.LIMITS:
		var limits: Array = RemoteDials.LIMITS[name]
		sets[0][name] = limits[0]
		sets[1][name] = limits[1]
		sets[2][name] = limits[i % 2]
		sets[3][name] = limits[(i + 1) % 2]
		i += 1
	for changes: Dictionary in sets:
		for played: Array in [[SIM, LONG], [SHORT_SIM, SHORT]]:
			_open_folder()
			var label := "%s under %s" % [played[0], JSON.stringify(changes)]
			var wire := Wire.new()
			wire.config = _config(changes)
			var layer := _layer(wire)
			wire.pump()
			eq(layer.changes(), changes, "%s: the changes are taken" % label)
			RunSave.clear()
			var run := Rules.new_run(layer.changes(), played[1])
			layer.began(run)
			ok(RulesDials.problems(run.dials.to_dict()).is_empty(), "%s: the run's numbers are ones the rules can use" % label)
			eq(run.dials.target_scale, float(changes.target_scale), "%s: the run is made with them" % label)
			var table := Table.new(run, layer, wire)
			table.settle()
			table.play_sim(played[0], played[1])
			ok(run.phase == "end" and not table.refused, "%s: the run plays to its end" % label)
			# And the save of such a run reads back at every rest.
			var reads := true
			for text: String in table.saves:
				_write(RunSave.path, text)
				reads = reads and not RunSave.read().is_empty()
			RunSave.clear()
			ok(reads, "%s: its save reads back at each of %d rests" % [label, table.saves.size()])
			_frames(layer, wire, 5)
			for id: String in wire.rows:
				ok(_plays_again(wire.rows[id]).ok, "%s: and its log plays again" % label)
			_close_folder()


# Play: the logs' folder cannot be written, or holds what is not a log: a run still begins,
# plays and ends.
func test_a_run_begins_plays_and_ends_whatever_the_logs_folder_holds() -> void:
	# A folder full of what is not a log, and twenty old logs.
	for server: Array in [_servers()[0], _more_servers()[0], _servers()[5]]:
		_open_folder()
		var ref := _ref()
		_old_logs(20)
		_rubbish()
		_write_bytes(PLAY_DATA.player_path, PackedByteArray([255, 0, 200, 10, 13]))
		var wire := _wire(server)
		var layer := _layer(wire)
		var table := _begin(layer, wire, ref.seed)
		ok(table.run.phase == "play", "a folder of rubbish, a server that %s: a run begins" % server[0])
		# More of it lands in the middle of the run.
		table.each = func(t: Table) -> void:
			if t.made == 20:
				_rubbish()
			if t.made == 40 and layer._log != null:
				_write(_log_path(layer._log.id), "the run's own log, overwritten")
			if t.made == 60:
				_clear(RunLog.dir)
		table.play_moves(ref.moves)
		_frames(layer, wire)
		eq(table.run.to_dict(), ref.end, "a folder of rubbish, a server that %s: the run ends the same" % server[0])
		ok(table.saves == ref.saves, "a folder of rubbish, a server that %s: with the same save at every rest" % server[0])
		_close_folder()

	# A file stands where the folder should be, and where the player's id should go; then, in
	# the middle of the run, folders stand where the log's own files should be.
	_open_folder()
	var short := _ref(SHORT, {}, SHORT_SIM)
	_write(_root.path_join("in_the_way"), "a file")
	RunLog.dir = _root.path_join("in_the_way")
	PLAY_DATA.player_path = _root.path_join("in_the_way").path_join("player.id")
	var wire := Wire.new()
	var layer := _layer(wire)
	var table := _begin(layer, wire, short.seed)
	ok(table.run.phase == "play" and table.run.heard.is_valid(), "a folder that cannot be made: a run begins, and is heard")
	table.each = func(t: Table) -> void:
		if t.made == 5:
			RunLog.dir = _root.path_join("runlogs")
			DirAccess.make_dir_recursive_absolute(_log_path(layer._log.id))
		if t.made == 8:
			DirAccess.remove_absolute(_log_path(layer._log.id))
			DirAccess.make_dir_recursive_absolute(_log_path(layer._log.id) + ".new")
	table.play_moves(short.moves)
	_frames(layer, wire)
	eq(table.run.to_dict(), short.end, "a folder that cannot be written: the run ends the same")
	ok(table.saves == short.saves, "a folder that cannot be written: with the same save at every rest")
	ok(wire.count("PUT") > 0, "a folder that cannot be written: the log is sent all the same")
	for id: String in wire.rows:
		ok(_plays_again(wire.rows[id]).ok, "a folder that cannot be written: and plays again")
	_close_folder()


# Play: what the layer costs. A hundred moves heard and rested, the first frame of a
# sitting with a full folder, and a whole run with the layer against without.
func test_a_hundred_moves_heard_and_rested_are_quick() -> void:
	for kind: String in ["a log from the start", "a log from the middle of a run", "a log from the start, no answer from the server"]:
		var best := INF
		for attempt in 2:
			_open_folder()
			var wire := Wire.new()
			if kind.ends_with("server"):
				wire.how = "never"
			var layer := _layer(wire)
			var spent := 0
			var moves := 0
			var heard: Array = []
			for ref: Dictionary in [_ref(), _ref(8)]:
				var table: Table
				if kind.contains("middle"):
					# A run kept after a few moves and taken up with no log of its own.
					var gone := Table.new(Rules.new_run({}, ref.seed))
					gone.settle()
					gone.play_moves(ref.moves, ref.rest_at[2])
					table = _take_up(layer, wire, gone.made)
				else:
					table = _begin(layer, wire, ref.seed)
				var before := table.made
				table.play_moves(ref.moves, before + mini(100 - moves, ref.moves.size() - before - 1))
				spent += table.spent
				heard.append_array(ref.moves.slice(before, table.made))
				moves += table.made - before
			# The hearing itself, which the rules pay for inside each move.
			var spare := RunLog.begin(null, "", "")
			var t0 := Time.get_ticks_usec()
			for entry: Variant in heard:
				spare.hear(entry)
			spent += Time.get_ticks_usec() - t0
			eq(moves, 100, "%s: a hundred moves" % kind)
			best = minf(best, spent / 1000.0)
			_close_folder()
		print("  100 moves heard, rested and stepped, %s: %.1f ms" % [kind, best])
		ok(best < 200.0, "%s: a hundred moves heard and rested cost %.1f ms, under 200" % [kind, best])

	# A whole run, move by move, with the layer and without.
	_open_folder()
	var ref := _ref()
	var with := INF
	var without := INF
	for attempt in 3:
		var t0 := Time.get_ticks_usec()
		var bare := Table.new(Rules.new_run({}, ref.seed))
		bare.settle()
		bare.play_moves(ref.moves)
		without = minf(without, (Time.get_ticks_usec() - t0) / 1000.0)
		var wire := Wire.new()
		var layer := _layer(wire)
		t0 = Time.get_ticks_usec()
		var table := _begin(layer, wire, ref.seed)
		table.play_moves(ref.moves)
		with = minf(with, (Time.get_ticks_usec() - t0) / 1000.0)
		_gone(layer)
	var n: int = ref.moves.size()
	print("  a run of %d moves, each kept at rest: %.1f ms without the layer, %.1f ms with it: %.3f ms a move more" % [n, without, with, (with - without) / n])
	ok((with - without) / n < 2.0, "the layer adds under 2 ms to a move (%.3f)" % ((with - without) / n))
	_close_folder()


func test_the_first_frame_of_a_sitting_with_a_full_folder_is_quick() -> void:
	_open_folder()
	var ref := _ref()
	# The run that is kept, with its log; then the folder as full as it can be left: logs as
	# long as a log may be, a file too long to be one, and rubbish.
	var wire := Wire.new()
	wire.how = "never"
	var layer := _layer(wire)
	var table := _begin(layer, wire, ref.seed)
	table.play_moves(ref.moves, ref.rest_at[10])
	_gone(layer)
	for i in 12:
		var run := Rules.new_run({}, 7000 + i)
		var record := RunLog.begin(run, "0123456789abcdef0123456789abcdef", GameVersion.text())
		while record._chars < RunLog.FULL_CHARS - 500:
			record.hear(["play", [10, 11, 12, 13, 14]])
		record.mark(run, 1)
		record.keep()
	_rubbish()
	wire = Wire.new()
	layer = PLAY_DATA.new()
	_layers.append(layer)
	PLAY_DATA.forced = true
	var t0 := Time.get_ticks_usec()
	layer.open(wire.send)
	var opened := (Time.get_ticks_usec() - t0) / 1000.0
	t0 = Time.get_ticks_usec()
	var kept := RunSave.read()
	var read := (Time.get_ticks_usec() - t0) / 1000.0
	t0 = Time.get_ticks_usec()
	layer.took_up(kept.run)
	var taken := (Time.get_ticks_usec() - t0) / 1000.0
	var worst := 0.0
	for i in 40:
		wire.clock += 0.016
		t0 = Time.get_ticks_usec()
		layer.sender.step(wire.clock)
		worst = maxf(worst, (Time.get_ticks_usec() - t0) / 1000.0)
		wire.pump()
	print("  a full folder (twelve logs of 150,000 characters, and rubbish): the layer opens in %.1f ms, the save reads in %.1f ms, the run is taken up in %.1f ms, the longest frame's step is %.1f ms" % [opened, read, taken, worst])
	ok(opened < 300.0, "the layer opens in under 300 ms (%.1f)" % opened)
	ok(taken < 300.0, "the run is taken up in under 300 ms (%.1f)" % taken)
	ok(worst < 100.0, "no frame's step is over 100 ms (%.1f)" % worst)
	table = Table.new(kept.run, layer, wire)
	table.made = ref.rest_at[10]
	table.settle()
	table.play_moves(ref.moves)
	eq(table.run.to_dict(), ref.end, "and the run plays on to the same end")
	# A new run with the folder still full.
	var files := _tree(RunLog.dir).size()
	t0 = Time.get_ticks_usec()
	RunSave.clear()
	var fresh_run := Rules.new_run(layer.changes(), SHORT)
	layer.began(fresh_run)
	var begun := (Time.get_ticks_usec() - t0) / 1000.0
	print("  a new run with %d files in the folder begins in %.1f ms" % [files, begun])
	ok(begun < 300.0, "a new run begins in under 300 ms with a full folder (%.1f)" % begun)
	eq(fresh_run.to_dict(), Rules.new_run({}, SHORT).to_dict(), "and is the run of its seed")
	_close_folder()


# ---------- the save, and taking a run up ----------

# Resume: the save written while a log hears is, byte for byte, the save of the same moves
# with no listener and no layer.
func test_the_save_is_the_same_text_with_the_layer_and_without() -> void:
	_open_folder()
	var ref := _ref()
	# With no listener at all, and nothing but the save in the folder.
	var bare := Table.new(Rules.new_run({}, ref.seed))
	bare.settle()
	var only_the_save := true
	bare.after = func(t: Table) -> void:
		if t.run.phase != "end" and _tree(_root) != ["run.json"]:
			only_the_save = false
	bare.play_moves(ref.moves)
	ok(not bare.run.heard.is_valid() and bare.saves.size() > 50, "the run is kept at %d rests with no listener" % bare.saves.size())
	ok(only_the_save, "and nothing but the save is in the folder")
	var keys: Array = JSON.parse_string(bare.saves[0]).keys()
	keys.sort()
	eq(keys, ["run", "story", "v"], "the save holds its version, the run and the story, no more")
	var run_keys: Array = JSON.parse_string(bare.saves[-1]).run.keys()
	_close_folder()
	for server: Array in [_more_servers()[0], _servers()[0], _servers()[5], _more_servers()[10]]:
		_open_folder()
		var wire := _wire(server)
		var layer := _layer(wire)
		var table := _begin(layer, wire, ref.seed)
		# The switch is turned off and on in the middle, and the player leaves now and then.
		table.each = func(t: Table) -> void:
			if t.made % 7 == 3:
				_leave(layer)
			if t.made == 30:
				_switch(false)
			if t.made == 45:
				_switch(true)
		table.play_moves(ref.moves)
		var label := "a server that %s" % server[0]
		eq(table.saves.size(), bare.saves.size(), "%s: the run is kept as often" % label)
		var differ := -1
		for i in mini(table.saves.size(), bare.saves.size()):
			if differ < 0 and table.saves[i].to_utf8_buffer() != bare.saves[i].to_utf8_buffer():
				differ = i
		eq(differ, -1, "%s: every save is the same, byte for byte" % label)
		eq(JSON.parse_string(table.saves[-1]).run.keys(), run_keys, "%s: the saved run has the fields it had, in their order" % label)
		ok(not table.saves[-1].contains("heard") and not table.saves[-1].contains(layer._log.id), "%s: and nothing of the log is in it" % label)
		_close_folder()


const AT_EVERY_BREAK := ["the log as it was left", "no log file", "a log cut short", "a log of another seed", "a log some moves behind", "a log some moves ahead", "the switch off, the log still there", "a server that never answers"]
const WARNS_AT_EVERY_REST := ["a folder where the log should be", "a folder that cannot be written"]


# What stands in the logs' folder, and what the server does, when the game is opened again.
# Each is [label, what is done to the folder (given the first sitting), the server, whether
# the switch is on].
func _second_sittings() -> Array:
	return [
		["the log as it was left", func(_first: Dictionary) -> void: pass, "serve", true],
		["no log file", func(_first: Dictionary) -> void: _clear(RunLog.dir), "serve", true],
		["no folder and no player's id", func(_first: Dictionary) -> void:
			_clear(RunLog.dir)
			DirAccess.remove_absolute(PLAY_DATA.player_path), "serve", true],
		["a log cut short", func(first: Dictionary) -> void: _write(_log_path(first.id), first.log.left(first.log.length() / 2)), "serve", true],
		["a log of rubbish", func(first: Dictionary) -> void: _write_bytes(_log_path(first.id), PackedByteArray([123, 255, 0, 34, 200, 7])), "serve", true],
		["an empty log", func(first: Dictionary) -> void: _write(_log_path(first.id), ""), "serve", true],
		["a folder where the log should be", func(first: Dictionary) -> void:
			DirAccess.remove_absolute(_log_path(first.id))
			DirAccess.make_dir_recursive_absolute(_log_path(first.id)), "serve", true],
		["a log of another seed", func(first: Dictionary) -> void:
			DirAccess.remove_absolute(_log_path(first.id))
			_old_logs(3), "serve", true],
		["a log some moves behind", func(first: Dictionary) -> void: _write(_log_path(first.id), first.log_behind), "serve", true],
		["a log some moves ahead", func(first: Dictionary) -> void: _write(_log_path(first.id), first.log_ahead), "serve", true],
		["a log some moves ahead that the server has whole", func(first: Dictionary) -> void:
			var data: Dictionary = JSON.parse_string(first.log_ahead)
			data.acked = data.at.n
			_write(_log_path(first.id), JSON.stringify(data)), "serve", true],
		["a log where the run stands, with moves that are not moves", func(first: Dictionary) -> void:
			var data: Dictionary = JSON.parse_string(first.log)
			for i in data.moves.size():
				data.moves[i] = [null, 7, "x", {"play": []}, ["no_such_move"], ["play", "x"], []][i % 7]
			_write(_log_path(first.id), JSON.stringify(data)), "serve", true],
		["a log where the run stands, with a base that is not a run", func(first: Dictionary) -> void:
			var data: Dictionary = JSON.parse_string(first.log)
			data.base = {"v": 99, "cards": "none"}
			data.changes = {"no_such_number": [1, 2], "target_scale": "x"}
			data.ending = [1]
			data.secs = -5
			data.acked = 999999
			_write(_log_path(first.id), JSON.stringify(data)), "serve", true],
		["twenty old logs and rubbish beside the log", func(_first: Dictionary) -> void:
			_old_logs(20)
			_rubbish(), "serve", true],
		["a folder that cannot be written", func(_first: Dictionary) -> void:
			_clear(RunLog.dir)
			_write(RunLog.dir, "a file where the folder was"), "serve", true],
		["a player's id of rubbish", func(_first: Dictionary) -> void:
			_clear(RunLog.dir)
			_write_bytes(PLAY_DATA.player_path, PackedByteArray([255, 254, 0, 1])), "serve", true],
		["a folder where the player's id should be", func(_first: Dictionary) -> void:
			_clear(RunLog.dir)
			DirAccess.remove_absolute(PLAY_DATA.player_path)
			DirAccess.make_dir_recursive_absolute(PLAY_DATA.player_path), "serve", true],
		["the switch off, the log still there", func(_first: Dictionary) -> void: pass, "serve", false],
		["the switch off, no log", func(_first: Dictionary) -> void: _clear(RunLog.dir), "serve", false],
		["a server that never answers", func(_first: Dictionary) -> void: pass, "never", true],
		["a server that never answers, and no log", func(_first: Dictionary) -> void: _clear(RunLog.dir), "never", true],
		["a server that refuses", func(_first: Dictionary) -> void: pass, "refuse", true],
		["a server that confirms more moves than there are", func(_first: Dictionary) -> void: pass, "ahead", true],
		["a server that asks for no logs", func(_first: Dictionary) -> void: pass, "stop", true],
	]


# The first sitting: the run of `ref` begun and played to its rest after `k` moves, where the
# game is closed. {id, save, stood, log, log_behind, log_ahead, rows}: the log's id, the
# save's text and the run as data when the game was closed, the log's file then, as it was a
# few rests before, and as it would be a few rests on; and what the server holds.
func _first_sitting(ref: Dictionary, k: int, config: String = NO_CHANGES) -> Dictionary:
	var wire := Wire.new()
	wire.config = config
	var layer := _layer(wire)
	wire.pump()
	var table := _begin(layer, wire, ref.seed)
	var id: String = layer._log.id
	var first := {"id": id, "log_behind": ""}
	var at_rest: int = ref.rest_at.find(k)
	var behind: int = ref.rest_at[maxi(at_rest - 3, 0)]
	var ahead: int = ref.rest_at[mini(at_rest + 3, ref.rest_at.size() - 1)]
	table.after = func(t: Table) -> void:
		if t.made == behind:
			first.log_behind = FileAccess.get_file_as_string(_log_path(id))
		if t.made == k:
			first.save = FileAccess.get_file_as_string(RunSave.path)
			first.stood = t.run.to_dict()
			first.log = FileAccess.get_file_as_string(_log_path(id))
			first.rows = wire.rows.duplicate(true)
	table.play_moves(ref.moves, ahead)
	first.log_ahead = FileAccess.get_file_as_string(_log_path(id))
	_gone(layer)
	# The game was closed at move k: the save and the log are as they were then.
	_write(RunSave.path, first.save)
	_write(_log_path(id), first.log)
	return first


# Resume: a run kept, the game closed, and the run taken up under every state of the logs'
# folder, the switch and the server: the save gives the run, and it plays on to the end it
# has when played without a break.
func test_a_kept_run_is_taken_up_and_plays_to_the_same_end_whatever_the_folder_holds() -> void:
	_open_folder()
	var ref := _ref()
	var breaks: Array = [ref.rest_at[ref.rest_at.size() / 2]]
	for place: String in ["alley", "lab"]:
		var i: int = ref.rest_phase.find(place)
		ok(i >= 0, "the run comes to rest in the %s" % place)
		if i >= 0:
			breaks.append(ref.rest_at[i])
	_close_folder()
	for sitting: Array in _second_sittings():
		# The states the game is most likely to meet are tried at each break; the ones that
		# warn at every rest, a few rests from the run's end.
		var tried: Array = [breaks[0]]
		if AT_EVERY_BREAK.has(sitting[0]):
			tried = breaks
		elif WARNS_AT_EVERY_REST.has(sitting[0]):
			tried = [ref.rest_at[-4]]
		for k: int in tried:
			_open_folder()
			var label := "%s, closed after move %d" % [sitting[0], k]
			var first := _first_sitting(ref, k)
			sitting[1].call(first)
			_autoload("Settings").send_play = sitting[3]
			var wire := Wire.new()
			wire.rows = first.rows
			match sitting[2]:
				"refuse":
					wire.how = "fixed"
					wire.status = 400
				"stop":
					wire.config = _config({}, "stop", false)
				_:
					wire.how = sitting[2]
			var layer := _layer(wire)
			wire.pump()
			eq(FileAccess.get_file_as_string(RunSave.path), first.save, "%s: opening the game leaves the save as it was" % label)
			var kept := RunSave.read()
			ok(not kept.is_empty(), "%s: the save gives the run" % label)
			if not kept.is_empty():
				eq(kept.run.to_dict(), first.stood, "%s: as it stood" % label)
			var table := _take_up(layer, wire, k)
			if table != null:
				eq(table.saves[0], first.save, "%s: kept again at its first rest, the save is the same text" % label)
				table.play_moves(ref.moves)
				ok(not table.refused, "%s: every move is made" % label)
				eq(table.run.to_dict(), ref.end, "%s: it plays on to the same end" % label)
				ok(table.saves == ref.saves.slice(ref.rest_at.find(k)), "%s: with the same save at every rest" % label)
				_frames(layer, wire)
				ok(not FileAccess.file_exists(RunSave.path), "%s: and no save is left" % label)
				if not sitting[3]:
					eq([wire.count("PUT"), _tree(RunLog.dir).size() - _tree(RunLog.dir).count(first.id + ".json")], [0, 0], "%s: nothing is sent, and no file is added" % label)
				# What the server holds plays again, and a log that reached the end ends where the run did.
				if not sitting[0].contains("not moves") and not sitting[0].contains("not a run"):
					for id: String in wire.rows:
						var again := _plays_again(wire.rows[id])
						ok(again.ok, "%s: the log the server holds plays again (%s at %d)" % [label, again.why, again.n])
						if again.ok and wire.rows[id].state == "ended":
							eq(again.run.to_dict(), ref.end, "%s: to the run's end" % label)
			_close_folder()


# Resume: a run kept under changed numbers keeps them, whatever the server says now.
func test_a_kept_run_keeps_the_numbers_it_began_with_whatever_the_server_says_now() -> void:
	var changes := {"target_scale": 0.9}
	_open_folder()
	var ref := _ref(LONG, changes)
	var plain := _ref()
	ok(ref.targets != plain.targets, "the targets of 0.9 are not the game's own")
	var k: int = ref.rest_at[6]
	_close_folder()
	var now_says := {
		"1.2": _config({"target_scale": 1.2}, "later"),
		"rubbish": "<html>",
		"an unknown name": _config({"no_such_number": 1}),
		"nothing, ever": "",
		"no changes": NO_CHANGES,
	}
	for says: String in now_says:
		for folder: String in ["its log", "no log"]:
			_open_folder()
			var label := "the server now says %s, %s" % [says, folder]
			var first := _first_sitting(ref, k, _config(changes, "first"))
			eq(first.stood.dials.target_scale, 0.9, "%s: the run was begun at 0.9" % label)
			if folder == "no log":
				_clear(RunLog.dir)
			var wire := Wire.new()
			wire.config = now_says[says]
			if says == "nothing, ever":
				wire.how = "never"
			wire.rows = first.rows
			var layer := _layer(wire)
			wire.pump()
			# The answer is there before the run is taken up, and asked for again as the title opens.
			layer.title_opened()
			var table := _take_up(layer, wire, k)
			ok(table != null, "%s: the run is read back" % label)
			if table != null:
				eq(table.run.dials.target_scale, 0.9, "%s: the run still has 0.9" % label)
				eq(layer.changes(), {"target_scale": 1.2} if says == "1.2" else {}, "%s: what the server says now is for the next new run" % label)
				eq(table.run.dials.target_scale, 0.9, "%s: and giving it out does not touch the run" % label)
				table.play_moves(ref.moves)
				eq(table.run.to_dict(), ref.end, "%s: it plays on to the end of the run of 0.9" % label)
				eq(table.targets, ref.targets.slice(ref.targets.size() - table.targets.size()), "%s: its rounds ask the targets of 0.9" % label)
				_frames(layer, wire)
				for id: String in wire.rows:
					var row: Dictionary = wire.rows[id]
					ok(_plays_again(row).ok, "%s: its log plays again" % label)
					if folder == "its log" and says != "nothing, ever":
						eq([row.config, row.changes], ["first", {"target_scale": 0.9}], "%s: and says the numbers the run was made with" % label)
				var next := _begin(layer, wire, SHORT)
				eq(next.run.dials.target_scale, 1.2 if says == "1.2" else 1.0, "%s: the next new run has what the server says now" % label)
			_close_folder()


# Resume: the switch turned off in the middle of a run, then on again.
func test_the_switch_turned_off_and_on_in_the_middle_of_a_run() -> void:
	for held: bool in [true, false]:
		_open_folder()
		var label := "the run held by the game" if held else "no run held by the game"
		var ref := _ref()
		var wire := Wire.new()
		var layer := _layer(wire)
		var table := _begin(layer, wire, ref.seed)
		if not held:
			_autoload("SceneFlow").run = null
		table.play_moves(ref.moves, ref.rest_at[8])
		var first_id: String = layer._log.id
		var sent := wire.count("PUT")
		_switch(false)
		eq(_tree(RunLog.dir) + _tree(_root).filter(func(name: String) -> bool: return name == "player.id"), [], "%s, off: the logs and the player's id are gone" % label)
		table.play_moves(ref.moves, ref.rest_at[20])
		_leave(layer)
		_frames(layer, wire, 5)
		eq([wire.count("PUT"), _tree(RunLog.dir)], [sent, []], "%s, off: the run plays on, and nothing is sent or written" % label)
		ok(FileAccess.file_exists(RunSave.path), "%s, off: the run is still kept" % label)
		_switch(true)
		table.play_moves(ref.moves)
		_frames(layer, wire)
		eq(table.run.to_dict(), ref.end, "%s: the run plays on to the same end" % label)
		ok(table.saves == ref.saves, "%s: with the same save at every rest" % label)
		var second: Variant = null
		for id: String in wire.rows:
			if id != first_id:
				second = wire.rows[id]
		eq(wire.rows.size(), 2, "%s: the server holds two logs" % label)
		if second != null:
			ok(second.base is Dictionary and second.state == "ended", "%s: the second begins from the run as it stood, and reaches the end" % label)
			var again := RulesReplay.play(second)
			ok(again.ok, "%s: and plays again (%s at %d)" % [label, again.why, again.n])
			if again.run != null:
				eq(again.run.to_dict(), ref.end, "%s: to the run's end" % label)
		ok(_plays_again(wire.rows[first_id]).ok, "%s: the first plays again as far as it went" % label)
		_close_folder()

	# Turned off and on again at every move of a run.
	_open_folder()
	var ref := _ref()
	var wire := Wire.new()
	var layer := _layer(wire)
	var table := _begin(layer, wire, ref.seed)
	table.each = func(t: Table) -> void:
		_switch(t.made % 2 == 0)
	table.after = func(t: Table) -> void:
		if t.made % 3 == 0:
			_switch(t.made % 2 == 1)
	table.play_moves(ref.moves)
	_frames(layer, wire)
	eq(table.run.to_dict(), ref.end, "the switch turned at every move: the run ends the same")
	ok(table.saves == ref.saves, "the switch turned at every move: with the same save at every rest")
	for id: String in wire.rows:
		ok(_plays_again(wire.rows[id]).ok, "the switch turned at every move: each log the server took plays again")
	_close_folder()


# Resume: the kept run given up for a new one while twenty logs wait to be sent.
func test_a_new_run_begins_at_once_with_twenty_logs_waiting() -> void:
	for server: String in ["never", "serve"]:
		_open_folder()
		var ref := _ref()
		var wire := Wire.new()
		wire.how = server
		var layer := _layer(wire)
		var table := _begin(layer, wire, 77)
		table.play_moves(_ref(8).moves.slice(0, 0))
		# Twenty runs' logs, left in this sitting.
		_old_logs(20)
		eq(_tree(RunLog.dir).size(), 21, "twenty logs wait, beside the kept run's")
		var asked := wire.calls.size()
		var t0 := Time.get_ticks_usec()
		RunSave.clear()
		var run := Rules.new_run(layer.changes(), ref.seed)
		layer.began(run)
		var took := (Time.get_ticks_usec() - t0) / 1000.0
		t0 = Time.get_ticks_usec()
		var bare := Rules.new_run({}, ref.seed)
		var took_bare := (Time.get_ticks_usec() - t0) / 1000.0
		print("  a new run with twenty logs waiting, a server that %s: %.2f ms, against %.2f ms for the run alone" % ["never answers" if server == "never" else "serves", took, took_bare])
		eq(run.to_dict(), bare.to_dict(), "a server that %s: the new run begins, the run of its seed" % server)
		eq(wire.calls.size(), asked, "a server that %s: nothing is asked of the server to begin it" % server)
		ok(took < 20.0, "a server that %s: it begins at once (%.2f ms)" % [server, took])
		ok(not FileAccess.file_exists(RunSave.path), "a server that %s: the run kept before is forgotten" % server)
		_autoload("SceneFlow").run = run
		table = Table.new(run, layer, wire)
		table.settle()
		var out_most := 0
		table.after = func(_t: Table) -> void:
			var out := 0
			for c: Dictionary in wire.calls:
				if c.method == "PUT" and not c.answered:
					out += 1
			out_most = maxi(out_most, out)
		table.play_moves(ref.moves)
		eq(table.run.to_dict(), ref.end, "a server that %s: and plays to the same end" % server)
		ok(table.saves == ref.saves, "a server that %s: with the same save at every rest" % server)
		if server == "serve":
			_frames(layer, wire, 60)
			eq(out_most, 0, "the waiting logs go one at a time, each answered before the next")
			# A new run leaves the newest ten of the logs not yet sent, beside its own.
			ok(wire.rows.size() >= RunLog.KEPT + 1, "and the server has every log that was left, and the new run's (%d)" % wire.rows.size())
		_close_folder()


# ---------- the calls, in any order ----------

# Every call a screen makes, and what reaches the layer besides, made hundreds of times in an
# order no screen would make them, on no run, on a run in each phase and on a run that has
# ended, with the switch turned and the layer closed and opened in between. No run is changed
# by any of it, and each can be played on to its end.
func test_the_calls_in_any_order_on_any_run_change_no_run() -> void:
	_open_folder()
	var ref := _ref()
	# A run in each phase, each with the count of moves that brought it there.
	var runs: Array = [null]
	var made: Array = [0]
	var seen := {}
	var probe := Rules.new_run({}, ref.seed)
	for i in ref.moves.size() + 1:
		if not seen.has(probe.phase) or i == ref.moves.size() / 2:
			seen[probe.phase] = true
			runs.append(RulesRun.from_dict(Rules._whole_numbers(JSON.parse_string(Rules.to_json(probe)))))
			made.append(i)
		if i < ref.moves.size():
			RulesReplay.step(probe, ref.moves[i])
	eq(seen.keys().size(), 5, "a run in each phase: %s" % JSON.stringify(seen.keys()))
	var before: Array = []
	for run: Variant in runs:
		before.append(null if run == null else run.to_dict())
	_close_folder()
	var kinds := {}
	for server: Array in [_more_servers()[0], _servers()[0], _servers()[5], _more_servers()[1], _more_servers()[10], _more_servers()[12], ["is not there: the layer is not active", "serve", 0, "", false, false]]:
		_open_folder()
		var wire := _wire(server)
		var layer := _layer(wire, not server[0].begins_with("is not there"))
		var state := 20261202
		for i in 500:
			state = (state * 1103515245 + 12345) & 0x7fffffff
			var run: RulesRun = runs[(state >> 16) % runs.size()]
			var pick := (state >> 8) % 16
			kinds[pick] = true
			match pick:
				0: layer.began(run)
				1: layer.took_up(run)
				2, 3: layer.rested(run)
				4: layer.ended(run)
				5: layer.changes()
				6: layer.title_opened()
				7: _leave(layer, Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
				8: _leave(layer, Node.NOTIFICATION_WM_CLOSE_REQUEST)
				9: _switch(not _autoload("Settings").send_play)
				10, 11: _frames(layer, wire, 1)
				12: _autoload("SceneFlow").run = run
				13: layer.close()
				14: layer.open(wire.send)
				15:
					# A save beside it, as the screens keep one.
					if run != null:
						RunSave.keep(run, [])
		_switch(true)
		_frames(layer, wire, 10)
		for i in runs.size():
			if runs[i] != null:
				eq(runs[i].to_dict(), before[i], "a server that %s: the run in %s is as it was" % [server[0], before[i].phase])
		_close_folder()
	eq(kinds.size(), 16, "every kind of call was made")
	# Each run is played on from where it stood, heard by whatever was left listening.
	_open_folder()
	for i in runs.size():
		if runs[i] == null:
			continue
		var table := Table.new(runs[i])
		table.made = made[i]
		table.play_moves(ref.moves)
		eq(runs[i].to_dict(), ref.end, "the run that stood in %s plays on to the same end" % before[i].phase)
	_close_folder()


# Each call in the orders a screen could get wrong: the run and its save are not touched.
func test_calls_in_the_wrong_order_leave_the_run_and_its_save_alone() -> void:
	_open_folder()
	var ref := _ref()
	var wire := Wire.new()
	var layer := _layer(wire)
	# The end before the beginning.
	var run := Rules.new_run(layer.changes(), ref.seed)
	layer.ended(run)
	layer.ended(null)
	eq([wire.count("PUT"), _tree(RunLog.dir)], [0, []], "ended before began: nothing is sent or kept")
	# At rest with no log: one begins, from the run as it stands.
	var table := Table.new(run, layer, wire)
	table.settle()
	ok(run.heard.is_valid() and layer._log.base is Dictionary, "rested with no log: a log begins from where the run stands")
	# Begun twice, taken up twice, begun after taken up.
	layer.began(run)
	layer.began(run)
	layer.took_up(run)
	layer.took_up(run)
	layer.began(run)
	table.play_moves(ref.moves, ref.rest_at[5])
	layer.took_up(run)
	layer.began(run)
	layer.rested(run)
	layer.rested(run)
	table.play_moves(ref.moves, ref.rest_at[9])
	# The end said in the middle of a run, then the run played on.
	layer.ended(run)
	layer.ended(run)
	table.play_moves(ref.moves)
	# And everything said again of a run that is over.
	layer.rested(run)
	layer.took_up(run)
	layer.began(run)
	layer.ended(run)
	layer.rested(run)
	_leave(layer)
	_frames(layer, wire)
	eq(run.to_dict(), ref.end, "the run ends the same")
	ok(table.saves == ref.saves, "with the same save at every rest")
	ok(not FileAccess.file_exists(RunSave.path), "and no save is left")
	# (A run said to have begun when it is in its middle or over gets a log that says it began
	# there, which does not play again: the cost of the wrong call is that log, and no more.)
	_close_folder()


# ---------- run after run ----------

# One sitting, run after run: runs ended and runs given up, new ones begun while the last
# one's log is out or failing, and moves made on a run the layer has let go of.
func test_run_after_run_in_one_sitting_each_is_the_run_of_its_seed() -> void:
	_open_folder()
	var refs: Array = [_ref(), _ref(SHORT, {}, SHORT_SIM), _ref(8)]
	var wire := Wire.new()
	var layer := _layer(wire)
	var servers := ["never", "fixed", "serve", "late", "ahead", "serve"]
	var old: Array = []
	for i in 12:
		var ref: Dictionary = refs[i % refs.size()]
		wire.how = servers[i % servers.size()]
		wire.status = [500, 400, 0][i % 3]
		wire.at_once = i % 4 == 3 and wire.how != "late"
		var table := _begin(layer, wire, ref.seed)
		# Every third run is played to its end; the others are given up at a rest.
		var upto: int = -1 if i % 3 == 0 else ref.rest_at[(i * 7) % ref.rest_at.size()]
		table.play_moves(ref.moves, upto)
		var label := "run %d (seed %d, a server that is %s)" % [i + 1, ref.seed, wire.how]
		eq(table.run.to_dict(), ref.end if upto < 0 else _stood(ref, upto), "%s: it is the run of its seed" % label)
		ok(table.saves == ref.saves.slice(0, table.saves.size()), "%s: with the same save at every rest" % label)
		if layer._log != null and not layer._log.dead:
			ok(layer._log_run == table.run, "%s: the layer's log is this run's" % label)
			# The runs before it are still there, and one of them is moved: this run's log does not hear it.
			var heard: int = layer._log.moves.size()
			for gone: Array in old:
				var t: Table = gone[0]
				if t.run.phase != "end" and t.made < gone[1].moves.size():
					ok(RulesReplay.step(t.run, gone[1].moves[t.made]), "%s: an older run can still be moved" % label)
					t.made += 1
			eq(layer._log.moves.size(), heard, "%s: and its moves are not heard by this run's log" % label)
		old.append([table, ref])
	ok(_tree(RunLog.dir).size() <= 12, "no more files than runs are left (%d)" % _tree(RunLog.dir).size())
	# The server comes back: what it is sent plays again.
	wire.at_once = false
	wire.flush()
	_frames(layer, wire, 80)
	ok(wire.rows.size() > 0, "the server is sent the logs that waited (%d)" % wire.rows.size())
	for id: String in wire.rows:
		var again := _plays_again(wire.rows[id])
		ok(again.ok, "a log of the sitting plays again (%s at %d)" % [again.why, again.n])
	_close_folder()


# Answers that come when nobody is left to hear them: the layer closed, opened again, or gone.
func test_answers_that_come_after_the_layer_is_closed_or_gone_are_dropped() -> void:
	_open_folder()
	var ref := _ref()
	var wire := Wire.new()
	wire.how = "late"
	var layer := _layer(wire)
	var table := _begin(layer, wire, ref.seed)
	table.play_moves(ref.moves, ref.rest_at[6])
	ok(wire.count("PUT") > 0, "a log is out")
	var files := _tree(_root)
	layer.close()
	wire.flush()
	eq(_tree(_root), files, "closed: the answers change no file")
	layer.rested(table.run)
	layer.ended(table.run)
	_leave(layer)
	eq(layer.changes(), {}, "closed: no changes are given")
	# Opened again on another wire, the old answers come a second time.
	var other := Wire.new()
	other.how = "late"
	layer.open(other.send)
	layer.took_up(table.run)
	table.wire = other
	table.play_moves(ref.moves, ref.rest_at[12])
	for asked: Dictionary in wire.calls:
		asked.answered = false
	wire.twice = true
	wire.flush("fixed")
	eq(layer.changes(), {}, "opened again: an answer to the old question is not taken")
	# The game is closed with requests out; the answers find nobody.
	var run := table.run
	_gone(layer)
	other.flush()
	ok(other.dropped > 0, "gone: the answers are dropped (%d)" % other.dropped)
	ok(not run.heard.is_valid(), "gone: the run is heard by nothing")
	table.layer = null
	table.play_moves(ref.moves)
	eq(run.to_dict(), ref.end, "the run plays on to the same end with the layer gone")
	_close_folder()


# ---------- the log of a kept run ----------
#
# Three ways the log of a run that is taken up again was once lost or split in two. None
# hindered play; what went wrong was what the server was told of the run.

# The first sitting of the three: the run played to its rest after `k` moves, and the game
# closed. The log's file is then as every such file is: the server has confirmed fewer moves
# than it holds, as the answer to the last send is not written until the next rest.
func _closed_in_the_middle(ref: Dictionary, k: int) -> Dictionary:
	var first := _first_sitting(ref, k)
	var data: Dictionary = JSON.parse_string(first.log)
	ok(int(data.acked) < int(data.at.n) and data.state == "playing", "the kept run's log is left not yet confirmed whole (%d of %d)" % [int(data.acked), int(data.at.n)])
	return first


# The game is opened again and the title stands for a moment: the sender, going
# through the kept logs, sends the kept run's own log; the player takes the run up while that
# send is out. Its good answer must not be counted against the log that is played: the run is
# sent on, to its end.
func test_a_run_taken_up_while_its_log_is_on_its_way_is_sent_to_its_end() -> void:
	_open_folder()
	var ref := _ref()
	var k: int = ref.rest_at[10]
	var first := _closed_in_the_middle(ref, k)
	var wire := Wire.new()
	wire.how = "late"
	wire.rows = first.rows
	# Frames a fiftieth of a second apart: the whole of this is well inside a request's time.
	wire.tick = 0.02
	var layer := _layer(wire)
	_frames(layer, wire, 5)
	eq([wire.count("PUT"), JSON.parse_string(wire.calls[-1].body).id], [1, first.id], "at the title, the kept run's log is sent")
	var table := _take_up(layer, wire, k)
	eq(layer._log.id, first.id, "the run is taken up with its log while that send is out")
	# The server answers, and serves from here on.
	wire.flush()
	wire.tick = 7.0
	table.play_moves(ref.moves)
	_frames(layer, wire, 60)
	eq(table.run.to_dict(), ref.end, "the run plays on to the same end")
	var ended := 0
	for id: String in wire.rows:
		if wire.rows[id].state == "ended":
			ended += 1
	eq(ended, 1, "the server is told of the run's end (it holds %d moves of %d)" % [int(wire.rows[first.id].at.n), ref.moves.size()])
	_close_folder()


# The same, with the title standing long enough for the answer to come before the run is
# taken up, as it nearly always will: the server now has the kept run's log whole, and the
# log must still be there to go on with, or the server holds the run as two, the first never
# ended.
func test_the_kept_runs_log_goes_on_after_the_title_has_stood_a_moment() -> void:
	_open_folder()
	var ref := _ref()
	var k: int = ref.rest_at[10]
	var first := _closed_in_the_middle(ref, k)
	var wire := Wire.new()
	wire.rows = first.rows
	wire.tick = 0.02
	var layer := _layer(wire)
	_frames(layer, wire, 5)
	var table := _take_up(layer, wire, k)
	ok(layer._log.id == first.id or layer._log.after == first.id, "the run is taken up with its own log, or with one that says which it follows (the file was removed at the title: %s)" % str(not FileAccess.file_exists(_log_path(first.id))))
	wire.tick = 7.0
	table.play_moves(ref.moves)
	_frames(layer, wire)
	eq(table.run.to_dict(), ref.end, "the run plays on to the same end")
	var playing := 0
	for id: String in wire.rows:
		if wire.rows[id].state == "playing":
			playing += 1
	eq(playing, 0, "no log of the run is left on the server as still being played")
	_close_folder()


# The same by another road, with no frame at the title: the player looks away
# while a move is still being shown, the log goes to the server with that move and is
# confirmed before the run comes to rest, so the file kept at that rest says the server has
# it whole. Opening the game must not tidy the kept run's log away with the others.
func test_the_kept_runs_log_goes_on_when_the_server_already_has_it_whole() -> void:
	_open_folder()
	var ref := _ref()
	var wire := Wire.new()
	var layer := _layer(wire)
	var table := _begin(layer, wire, ref.seed)
	var k: int = ref.rest_at[10]
	table.each = func(t: Table) -> void:
		if t.made == k:
			_leave(layer)
			wire.pump()
	table.play_moves(ref.moves, k)
	var id: String = layer._log.id
	var kept_log: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_log_path(id)))
	eq([int(kept_log.acked), kept_log.state], [int(kept_log.at.n), "playing"], "the kept run's log is one the server has whole")
	_gone(layer)
	# The next sitting.
	wire = Wire.new()
	layer = _layer(wire)
	wire.pump()
	table = _take_up(layer, wire, k)
	ok(table != null, "the run is read back")
	if table != null:
		ok(layer._log.id == id or layer._log.after == id, "the run is taken up with its own log, or with one that says which it follows")
		table.play_moves(ref.moves)
		eq(table.run.to_dict(), ref.end, "the run plays on to the same end")
	_close_folder()
