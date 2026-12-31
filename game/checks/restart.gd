## Restarts the game with clicks in the pause menu, and looks at the game that follows.
##
## Run with `-- --new --script=res://checks/restart.gd --who=man`. The scene loads twice, and
## this script runs in both.
extends "res://checks/play.gd"

static var left := Vector3.ZERO
static var who := ""


func run(main: Node) -> void:
	game = main
	Saving.path = "user://check-%d.json" % OS.get_process_id()
	await wait(1.0)
	if not game.restarted:
		game.player.gain("stick", 5)
		game.sky.hours += 30.0
		game.player.position += Vector3(20, 0, 0)
		left = game.player.position
		who = game.player.body.who
		game.menu.open(true)
		await click("Restart")
		check(not game.restarted and game.menu.visible, "the first click only asks")
		await click("Leave this castaway and begin again?")
		# The restart takes this script away with the scene.
		if not is_inside_tree():
			return
		check(false, "the game restarts")
		get_tree().quit(1)
		return
	check(game.player.bag.is_empty() and game.sky.hours < 24.0, "a new game: an empty bag on the first day")
	check(game.player.position.distance_to(left) > 10.0 and game.crafting.boats.is_empty(), "back on the first beach")
	check(not Trial.on or game.player.body.who == who, "in the test mode the same castaway: %s" % game.player.body.who)
	check(game.playing and not get_tree().paused and InputMap.action_get_events("forward").size() == 1, "the new game runs, with its keys")
	check(not FileAccess.file_exists(Saving.path), "no saved game is in the way")
	DirAccess.rename_absolute(Saving.path + ".before", Saving.path)
	check(Saving.read(game) and game.player.has("stick", 5) and game.player.position.distance_to(left) < 3.0, "the game left behind can be read back")
	DirAccess.remove_absolute(Saving.path)
	print("restart: %s" % ("all good" if failures == 0 else "%d failures" % failures))
	get_tree().quit(mini(failures, 1))


func click(text: String) -> void:
	await wait(0.2)
	var button: Button = game.menu.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text == text)[0]
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = get_viewport().get_screen_transform() * button.get_global_rect().get_center()
		event.global_position = event.position
		Input.parse_input_event(event)
		for k in 2:
			if is_inside_tree():
				await get_tree().process_frame
