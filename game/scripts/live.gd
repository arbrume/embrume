## The debug mode, `--live`: notes drawn on the picture with F8, and a socket through which
## `tools/live.py` looks into the running game, replaces its scripts and shaders, and hands the
## game over to a new build. docs/live.md describes it.
class_name Live
extends Node

const NOTES := "user://notes"
## Where the tool finds the port and the key of the running game.
const DOOR := "user://live.json"
const HANDOVER := "user://handover.json"
const READY := "user://handover.ready"
const PARCEL := "user://handover-save.json"
const LONGEST := 4 << 20

var game: Node
var annotate := Annotate.new()

var _server := TCPServer.new()
var _key := Crypto.new().generate_random_bytes(16).hex_encode()
var _peers: Array[Dictionary] = []
var _ears := Ears.new()
var _leaving := false
## Process of the new build while it loads, until it has the game.
var _successor := 0
## Errors heard since the last reload began.
var _recent: Array[Dictionary] = []


## Hears the errors of the engine, which come from any thread.
class Ears extends Logger:
	var _lock := Mutex.new()
	var _heard: Array[Dictionary] = []

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor: bool, kind: int, traces: Array[ScriptBacktrace]) -> void:
		var error := {
			kind = ["error", "warning", "script", "shader"][kind], where = "%s:%d %s" % [file, line, function],
			what = rationale if rationale != "" else code,
			trace = "\n".join(traces.map(func(t: ScriptBacktrace) -> String: return t.format())),
		}
		_lock.lock()
		if _heard.size() < 200:
			_heard.append(error)
		_lock.unlock()

	func _log_message(_message: String, _error: bool) -> void:
		pass

	func take() -> Array[Dictionary]:
		_lock.lock()
		var out := _heard
		_heard = []
		_lock.unlock()
		return out


func setup(main: Node) -> void:
	game = main
	process_mode = Node.PROCESS_MODE_ALWAYS
	OS.add_logger(_ears)
	add_child(annotate)
	annotate.setup(main)
	annotate.noted.connect(func(note: Dictionary) -> void: _tell({event = "note", note = note}))
	# Only programs of this computer reach the port, and only those that can read the key.
	if _server.listen(0, "127.0.0.1") != OK:
		push_error("the debug mode has no port")
		return
	var file := FileAccess.open(DOOR, FileAccess.WRITE)
	file.store_string(JSON.stringify({
		port = _server.get_local_port(), key = _key, pid = OS.get_process_id(),
		game = ProjectSettings.globalize_path("res://"), notes = ProjectSettings.globalize_path(NOTES),
	}))


func _exit_tree() -> void:
	OS.remove_logger(_ears)
	if _successor > 0 and OS.is_process_running(_successor):
		OS.kill(_successor)
	var door: Variant = JSON.parse_string(FileAccess.get_file_as_string(DOOR))
	if door is Dictionary and door.get("key") == _key:
		DirAccess.remove_absolute(DOOR)


func _process(_delta: float) -> void:
	while _server.is_connection_available():
		_peers.append({peer = _server.take_connection(), bytes = PackedByteArray(), listens = false})
	for p in _peers:
		var peer: StreamPeerTCP = p.peer
		peer.poll()
		var count := peer.get_available_bytes() if peer.get_status() == StreamPeerTCP.STATUS_CONNECTED else 0
		if count > 0:
			p.bytes.append_array(peer.get_data(count)[1])
		var end: int = p.bytes.find(10)
		if end >= 0:
			var line: String = p.bytes.slice(0, end).get_string_from_utf8()
			p.bytes = p.bytes.slice(end + 1)
			_answer(p, line)
		elif p.bytes.size() > LONGEST:
			peer.disconnect_from_host()
	_peers = _peers.filter(func(p: Dictionary) -> bool: return p.peer.get_status() == StreamPeerTCP.STATUS_CONNECTED)
	for error in _ears.take():
		_recent.append(error)
		_tell({event = "error", error = error})
		for p in _peers:
			if p.has("errors"):
				p.errors.append(error)


func _tell(event: Dictionary) -> void:
	for p in _peers:
		if p.listens:
			_send(p, event)


func _send(p: Dictionary, what: Dictionary) -> void:
	p.peer.put_data((JSON.stringify(what) + "\n").to_utf8_buffer())


func _answer(p: Dictionary, line: String) -> void:
	var ask: Variant = JSON.parse_string(line)
	# A web page can reach a local port too: without the key, nothing is read further.
	if not ask is Dictionary or str(ask.get("key", "")) != _key:
		p.peer.disconnect_from_host()
		return
	p.errors = []
	var reply := {}
	match ask.get("do", ""):
		"state":
			reply = Sight.state(game)
		"listen":
			p.listens = true
		"say":
			game.hud.say(str(ask.text))
		"picture":
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(ask.file)
		"run":
			reply = await _run(str(ask.code))
		"reload":
			reply = await _reload(ask.files)
		"handover":
			reply = await _hand_over(str(ask.game))
		_:
			reply = {failed = "unknown request"}
	# Errors are gathered once a frame.
	await get_tree().process_frame
	await get_tree().process_frame
	reply.errors = p.errors
	p.erase("errors")
	_send(p, reply)


## Runs the body of a function that knows `game`, the main node.
func _run(code: String) -> Dictionary:
	var script := GDScript.new()
	script.source_code = "extends RefCounted\n\n\nfunc run(game: Node) -> Variant:\n\t%s\n\treturn null\n" % code.replace("\n", "\n\t")
	if script.reload() != OK:
		return {failed = "the code does not compile"}
	var value: Variant = await script.new().run(game)
	return {value = value if value is String else var_to_str(value) if not value is Object else str(value)}


## Reads scripts and shaders again from their files. Objects keep their values; when one file
## fails, all go back to what they were.
func _reload(files: Array) -> Dictionary:
	# Godot crashes when a script is replaced while one of its functions runs.
	if (get_script() as GDScript).resource_path in files:
		return {failed = "live.gd cannot be replaced while it runs: hand over to a new build instead"}
	var before := {}
	for file: String in files:
		if ResourceLoader.has_cached(file):
			var kept := load(file)
			before[kept] = kept.source_code if kept is GDScript else kept.code
	var known := {}
	for script: Resource in before:
		if script is GDScript:
			known[script] = _variables(script)
	var failed := ""
	_recent.clear()
	for source: Resource in before:
		var text := FileAccess.get_file_as_string(source.resource_path)
		if source is GDScript:
			source.source_code = text
		else:
			source.code = text
	for source: Resource in before:
		if source is GDScript and source.reload(true) != OK:
			failed = source.resource_path
			break
	if failed == "":
		for script: GDScript in known:
			_fill(script, _variables(script).filter(func(v: String) -> bool: return v not in known[script]))
		# Shaders that include a changed file are compiled some frames later.
		for k in 4:
			await get_tree().process_frame
		for error in _recent:
			if error.kind == "shader":
				failed = "%s: %s" % [error.where, error.what]
	if failed == "":
		return {reloaded = before.keys().map(func(r: Resource) -> String: return r.resource_path)}
	for source: Resource in before:
		if source is GDScript:
			source.source_code = before[source]
		else:
			source.code = before[source]
	for source: Resource in before:
		if source is GDScript:
			source.reload(true)
	return {failed = "%s does not compile; the game goes on with the former version" % failed}


func _variables(script: GDScript) -> Array:
	return script.get_script_property_list().filter(func(v: Dictionary) -> bool: return v.usage & PROPERTY_USAGE_SCRIPT_VARIABLE).map(func(v: Dictionary) -> String: return v.name)


## Gives new variables their first values, which a reload leaves empty.
func _fill(script: GDScript, names: Array) -> void:
	if names.is_empty():
		return
	for node in get_tree().root.find_children("*", "", true, false):
		if node.get_script() == script:
			var fresh: Node = script.new()
			for called: String in names:
				node.set(called, fresh.get(called))
			fresh.free()


## Starts the game of another folder behind this one, and leaves once it is ready to go on.
func _hand_over(folder: String) -> Dictionary:
	if not game.playing or annotate.visible or _leaving:
		return {failed = "the game is busy: a note, a choice or another handover is open"}
	if not FileAccess.file_exists(folder.path_join("project.godot")) or not DirAccess.dir_exists_absolute(folder.path_join(".godot")):
		return {failed = "%s holds no imported game" % folder}
	_leaving = true
	for file: String in [READY, HANDOVER, PARCEL]:
		DirAccess.remove_absolute(file)
	var eye: Vector3 = game.camera.global_position
	var arguments: PackedStringArray = ["--path", folder]
	if AudioServer.get_driver_name() == "Dummy":
		arguments.append_array(["--audio-driver", "Dummy"])
	arguments.append_array(["--", "--live", "--resume=%f,%f,%f" % [eye.x, eye.y, eye.z]])
	for kept in OS.get_cmdline_user_args():
		if kept.begins_with("--world=") or kept.begins_with("--data=") or kept == "--test":
			arguments.append(kept)
	var pid := OS.create_process(OS.get_executable_path(), arguments)
	_successor = pid
	game.hud.say("A new build is loading.")
	var patience := Time.get_ticks_msec() + 120000
	while not FileAccess.file_exists(READY):
		await get_tree().create_timer(0.2).timeout
		if pid < 0 or not OS.is_process_running(pid) or Time.get_ticks_msec() > patience:
			if pid > 0 and OS.is_process_running(pid):
				OS.kill(pid)
			_successor = 0
			_leaving = false
			game.hud.say("The new build does not start: this one goes on.")
			return {failed = "the new build does not start"}
	while not game.playing or annotate.visible:
		await get_tree().process_frame
	_pack()
	_successor = 0
	# The reply leaves before the game does.
	get_tree().create_timer(0.3).timeout.connect(get_tree().quit)
	return {pid = pid}


## Writes the game and what a save leaves out: speeds, waves, the window.
func _pack() -> void:
	Saving.write(game, PARCEL)
	var player: Player = game.player
	var state := {
		forced = game.sky.forced, forced_from = game.sky.forced_from, time = game.time, pitch = player.pitch, yaw = player.yaw, velocity = player.velocity, stamina = player.stamina, soaked = player.soaked,
		speed = game.sky.speed, paused = game.menu.visible or (game.trial != null and game.trial.visible), safe = Trial.safe, last = Trial.last, mode = DisplayServer.window_get_mode(),
		size = DisplayServer.window_get_size(), place = DisplayServer.window_get_position(), save = Saving.path,
		boats = game.crafting.boats.map(func(b: Boat) -> Array:
			return [b.global_transform, b.linear_velocity, b.angular_velocity, b.sail, b.rudder, b.bilge]),
	}
	var file := FileAccess.open(HANDOVER + ".new", FileAccess.WRITE)
	file.store_string(var_to_str(state))
	file.close()
	DirAccess.rename_absolute(HANDOVER + ".new", HANDOVER)


## In the new game: loads what is in sight, says so, and waits for the state of the old one.
static func take_over(main: Node, eye: Vector3) -> Dictionary:
	main.camera.global_position = eye
	main.sky.settle(eye)
	await main.get_tree().create_timer(0.5).timeout
	while not main.landscape.forest.settled():
		await main.get_tree().process_frame
	FileAccess.open(READY, FileAccess.WRITE).close()
	var patience := Time.get_ticks_msec() + 600000
	while not FileAccess.file_exists(HANDOVER):
		await main.get_tree().process_frame
		if Time.get_ticks_msec() > patience:
			main.get_tree().quit(1)
			return {}
	return str_to_var(FileAccess.get_file_as_string(HANDOVER))


## In the new game: goes on where the old one stopped.
static func restore(main: Node, state: Dictionary) -> void:
	Saving.path = state.save
	Saving.read(main, PARCEL)
	var player: Player = main.player
	main.time = state.time
	main.sky.speed = state.speed
	main.sky.forced = state.get("forced", {})
	main.sky.forced_from = state.get("forced_from", -INF)
	Trial.safe = state.get("safe", false)
	Trial.last = state.get("last", {})
	for key: String in ["pitch", "yaw", "velocity", "stamina", "soaked"]:
		player.set(key, state[key])
	for k in main.crafting.boats.size():
		var boat: Boat = main.crafting.boats[k]
		var was: Array = state.boats[k]
		boat.global_transform = was[0]
		boat.linear_velocity = was[1]
		boat.angular_velocity = was[2]
		boat.sail = was[3]
		boat.rudder = was[4]
		boat.bilge = was[5]
		boat.time = state.time
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(state.size)
	DisplayServer.window_set_position(state.place)
	DisplayServer.window_set_mode(state.mode)
	DisplayServer.window_move_to_foreground()
	for file: String in [READY, HANDOVER, PARCEL]:
		DirAccess.remove_absolute(file)
