## Follows the tutorial from the beach to the first morning.
##
## Run with `-- --new --script=res://checks/tutorial.gd`; `--pictures=FOLDER` shows its panel.
extends "res://checks/play.gd"


func _init() -> void:
	called = "tutorial"
	parts = ["unasked", "lessons"]


func unasked() -> void:
	check(game.tutorial.step == -1 and not game.hud._lesson.visible, "off unless one asks for it")


## Waits a little, and tells whether the lesson moved on to a step.
func reached(step: int, what: String) -> void:
	await wait(0.25)
	check(game.tutorial.step == step, "%s: step %d" % [what, game.tutorial.step])


func lessons() -> void:
	var player: Player = game.player
	var tutorial: Tutorial = game.tutorial
	game.sky.hours = 9.0
	game.menu.open(true)
	game.menu.lessons_asked.emit()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await reached(0, "asked for in the menu")
	await picture("lesson")
	stand(player.position + Vector3(14, 0, 0))
	await reached(1, "walked")
	for item: String in ["stick", "flint"]:
		player.gain(item)
	player.gain("fibre", 4)
	await reached(2, "gathered")
	game.crafting.make(recipe("rope"))
	game.crafting.make(recipe("axe"))
	await reached(3, "made an axe")
	game.woods.felled.append(-1)
	await reached(4, "felled a tree")
	game.woods.felled.clear()
	player.gain("berries")
	player.eat("berries")
	await reached(5, "ate")
	for item: String in ["stick", "stone", "rope", "fibre"]:
		player.gain(item, 40)
	var fire: Dictionary = game.crafting.put("campfire", player.position + Vector3(1.5, 0, 0), 0.0)
	await reached(6, "lit a fire")
	player.fighting.raise(true)
	await wait(0.1)
	player.fighting.dodge()
	await reached(7, "raised the axe and leapt")
	game.crafting.make(recipe("rod"))
	player.gain("trout")
	game.angling.landed += 1
	await reached(8, "caught a fish")
	game.crafting.make(recipe("cooked_fish"))
	await reached(9, "cooked it")
	await picture("lesson_roof")
	game.crafting.put("shelter", player.position + Vector3(0, 0, -3), 0.0)
	await reached(10, "built a roof")
	tutorial.skip()
	await reached(11, "read of storms")
	game.sky.hours = 19.0
	await reached(11, "the evening is not the end")
	stand(game.crafting.home)
	fire.fuel = 12.0
	check(player.offer().get("text", "").begins_with("Sleep"), "a bed for the night is offered: %s" % player.offer().get("text", ""))
	game.crafting.sleep()
	await reached(-1, "the first morning ends it")
	check(not game.hud._lesson.visible, "and its panel is gone")
	tutorial.start()
	for k in 12:
		await get_tree().process_frame
		tutorial.skip()
	await reached(-1, "every step can be skipped")
