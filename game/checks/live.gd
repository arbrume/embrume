## The debug mode: a note drawn with F8, what it keeps, and a reload that keeps values.
##
## Run with `-- --live --new --script=res://checks/live.gd --who=man`. It removes its note.
extends "res://checks/play.gd"


func run(main: Node) -> void:
	game = main
	process_mode = Node.PROCESS_MODE_ALWAYS
	var live: Live = game.get_children().filter(func(n: Node) -> bool: return n is Live)[0]
	Saving.path = "user://check-%d.json" % OS.get_process_id()
	var older := FileAccess.open(Saving.path, FileAccess.WRITE)
	older.store_string("an older game")
	older.close()
	var kept := {}
	live.annotate.noted.connect(func(note: Dictionary) -> void: kept.merge(note))
	await wait(2.0)
	key(KEY_F8)
	await wait(0.5)
	check(live.annotate.visible and get_tree().paused, "F8 stops the game for a note")
	var from := get_viewport().get_screen_transform() * (get_viewport().get_visible_rect().size * Vector2(0.75, 0.8))
	for k in 6:
		var event: InputEventMouse = InputEventMouseButton.new() if k in [0, 5] else InputEventMouseMotion.new()
		if event is InputEventMouseButton:
			event.button_index = MOUSE_BUTTON_LEFT
			event.pressed = k == 0
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if k < 5 else 0
		event.position = from + Vector2(k * 12, 0)
		event.global_position = event.position
		Input.parse_input_event(event)
		await get_tree().process_frame
	key(KEY_A, "a")
	key(KEY_ENTER)
	await wait(1.5)
	check(kept.get("text", "") == "a" and not get_tree().paused, "Enter keeps the note and the game goes on")
	check(kept.marks.size() == 1 and kept.marks[0].drawn and kept.marks[0].sees.middle.surface == "ground", "the stroke lies on the ground")
	for file: String in ["note.json", "picture.png", "marked.png", "save.json"]:
		check(FileAccess.file_exists(kept.folder + "/" + file), "the note has its %s" % file)
		DirAccess.remove_absolute(kept.folder + "/" + file)
	DirAccess.remove_absolute(kept.folder)
	live._pack()
	check(FileAccess.get_file_as_string(Saving.path) == "an older game", "a note and a handover leave the saved game alone")
	check(Saving.write(game) and FileAccess.get_file_as_string(Saving.path + ".old") == "an older game", "the next save keeps the older one")
	for file: String in [Live.HANDOVER, Live.PARCEL, Saving.path, Saving.path + ".old"]:
		DirAccess.remove_absolute(file)
	game.player.gain("stone", 7)
	var reply := await live._reload(["res://scripts/player.gd", "res://shaders/sea.gdshader"])
	check(reply.get("reloaded", []).size() == 2 and game.player.has("stone", 7), "a reload keeps the values")
	reply = await live._reload(["res://scripts/player.gd", "res://scripts/live.gd"])
	check("hand over" in reply.get("failed", ""), "live.gd is not replaced while it runs")
	print("live: %s" % ("all good" if failures == 0 else "%d failures" % failures))
	get_tree().quit(mini(failures, 1))


func key(code: Key, letter := "") -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.unicode = letter.unicode_at(0) if letter != "" else 0
	event.pressed = true
	Input.parse_input_event(event)
