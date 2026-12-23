## Shows again what a note of the debug mode shows, in a game of its own.
##
## Run with `-- --new --script=res://checks/note.gd --note=FOLDER --out=FILE.png`.
extends Node


func run(main: Node) -> void:
	var folder := ""
	var out := "note.png"
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--note="):
			folder = argument.trim_prefix("--note=")
		elif argument.begins_with("--out="):
			out = argument.trim_prefix("--out=")
	var note: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder + "/note.json"))
	var state: Dictionary = note.state
	main.playing = false
	main.hud.visible = false
	Saving.path = folder + "/save.json"
	Saving.read(main)
	main.time = state.time
	main.sky.hours = state.hours
	main.sky.speed = 0.0
	main.landscape.forest.quality = state.settings.quality
	main.player.time = state.time
	main.player.third = state.settings.third
	main.player.yaw = state.yaw
	main.player.pitch = state.pitch
	DisplayServer.window_set_size(Vector2i(state.window[0], state.window[1]))
	main.player.advance(0.0)
	main.camera.global_transform = str_to_var(state.camera)
	main.camera.fov = state.fov
	await main.picture(out)
	get_tree().quit()
