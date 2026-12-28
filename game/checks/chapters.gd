## Begins every chapter of the test mode and looks at the game it gives, then goes through its menu.
##
## Run with `-- --test --new --script=res://checks/chapters.gd`; `--parts=north,bear,menu` plays some of it, and
## `--pictures=FOLDER` shows them. The scene loads once for each chapter, and this script with it.
extends "res://checks/play.gd"

static var left: Array = []
static var failed := 0
static var begun := false

var player: Player


func run(main: Node) -> void:
	game = main
	player = main.player
	var kept := Saving.path
	if not begun:
		begun = true
		left = Chapters.ALL.keys() + ["menu"]
		for argument in OS.get_cmdline_user_args():
			if argument.begins_with("--parts="):
				left = Array(argument.trim_prefix("--parts=").split(","))
		check(Trial.on and kept == Trial.SAVE, "the test mode has a saved game of its own")
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--pictures="):
			folder = argument.trim_prefix("--pictures=")
	Saving.path = "user://check-%d.json" % OS.get_process_id()
	if not Trial.last.is_empty() and Trial.last.sort == "chapter" and not left.is_empty() and left[0] == Trial.last.name:
		await _look(left.pop_front())
	failed += failures
	if not left.is_empty() and left[0] != "menu":
		# The scene cannot be replaced while it still comes in.
		await get_tree().process_frame
		game.trial.pick("chapter", left[0])
		return
	failures = 0
	if not left.is_empty():
		await _menu()
	failed += failures
	print("chapters: %s" % ("all good" if failed == 0 else "%d failures" % failed))
	DirAccess.remove_absolute(Saving.path)
	get_tree().quit(mini(failed, 1))


func _look(key: String) -> void:
	var cave: Cave = game.landscape.cave
	var land := Graph.LANDS.find_custom(func(l: Dictionary) -> bool: return l.key == key) if Chapters.ALL[key].has("land") else -1
	await wait(3.0)
	print("      %s: day %d, %.1f h, wind %.1f m/s, %.0f kg: %s" % [key, int(game.sky.hours / 24.0) + 1, fposmod(game.sky.hours, 24.0), game.sky.wind.length(), player.weight(), player.bag])
	check(game.playing and player.health > 95.0 and game.storm.force == 0.0, "%s: up and well, in fair weather" % key)
	check(player.weight() < Player.REACH_CARRY * 0.6, "a bag one can walk with")
	await picture(key)
	match key:
		"waking":
			check(player.bag.is_empty() and game.sky.hours < 24.0, "a new game")
		"settled":
			var boat: Boat = game.crafting.boats[0]
			check(player.has("coat") and player.has("axe") and not player.has("crampons"), "what the first island gives before the great bear")
			check(game.crafting.sheltered(game.crafting.home), "the bed is under a roof")
			check(game.crafting.building.houses[0].pieces.size() == Chapters.HUT.size() and game.crafting.building._settle(game.crafting.building.houses[0]).is_empty(), "every piece of the hut holds")
			check(game.crafting.waking_place().distance_to(game.crafting.home) < 0.1, "and one wakes by it")
			check(boat.anchor != null and boat.global_position.distance_to(player.position) < 120.0, "a boat at anchor, %.0f m away" % boat.global_position.distance_to(player.position))
			check(absf(player.position.y - game.world.height(player.position.x, player.position.z)) < 0.6, "on the ground")
		"cave":
			check(not cave.holds(player.position) and player.position.distance_to(cave.places.mouth) < 15.0 and game.sky.day_light() > 0.5, "before the mouth, by day")
			check(player.has("torch") and player.has("spear") and player.has("bandage"), "ready for the dark and for a fight")
		"bear":
			check(cave.holds(player.position) and not cave.fighting() and not cave.opened, "in the hall, and it sleeps")
			player.position += cave.places.inward * 4.0
			await wait(1.0)
			check(cave.fighting(), "it wakes at a few steps")
			Trial.safe = true
			player.hurt(80.0, cave.guard.at)
			check(player.health > 95.0, "without damage, a blow takes nothing")
			Trial.safe = false
			player.hurt(20.0, cave.guard.at)
			check(player.health < 95.0, "with it, it does: %.0f left" % player.health)
		"table":
			check(cave.guard.dead and cave.opened and cave.clue == null, "the bear is dead, the chamber open, the table unread")
	if land > 0:
		var boat := player.boat
		check(boat != null and boat.kind == "karve" and boat.stone, "aboard, with an anchor")
		if boat:
			check(game.landscape.depth(boat.global_position.x, boat.global_position.z) > 3.0 and boat.bilge < 50.0, "afloat over %.0f m of water" % game.landscape.depth(boat.global_position.x, boat.global_position.z))
			print("      with %s" % [boat.fits.keys()])
		for kind: String in Graph.STATIONS:
			if Graph.STATIONS[kind].land == key:
				var away: float = Crossing.nearest(game.stations.all[kind].at, player.position).distance_to(player.position)
				check(away < 3000.0, "the %s is %.0f m away" % [Graph.STATIONS[kind].name.to_lower(), away])
		var lacks: Array = Graph.LANDS[land].needs.filter(func(n: String) -> bool: return not player.has(n) and not (boat and (boat.kind == n or boat.fits.has(n))))
		check(lacks.is_empty(), "with all that the island asks for %s" % [lacks])
		check(cave.opened and cave.clue != null and cave.guard.dead, "the cave is done with")


func _press(key: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.pressed = down
		Input.parse_input_event(event)


func _menu() -> void:
	var trial: Trial = game.trial
	var sky: Sky3D = game.sky
	game.trial.welcome()
	await wait(3.0)
	check(trial.visible, "without a chapter, the menu opens by itself")
	await picture("menu")
	trial.open(false)
	stand(game.crafting.beach)
	_press(KEY_F9)
	await wait(0.3)
	check(trial.visible and get_tree().paused, "F9 stops the game and opens the menu")
	_press(KEY_ESCAPE)
	await wait(0.3)
	check(not trial.visible and not get_tree().paused and not game.menu.visible, "Escape closes it, and opens no other")
	await _note_over_menu()
	var button := func(text: String) -> Button: return trial.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text == text)[0]
	trial.open(true)
	button.call("Storm now").pressed.emit()
	await wait(1.5)
	var from: float = deg_to_rad(sky.here.bearing)
	check(Vector2(-sin(from), cos(from)).dot(sky.wind.normalized()) > 0.99, "the screen names the way of that wind")
	check(game.storm.force > 0.9 and sky.here.rain > 8.0, "a storm at once: %.0f m/s" % sky.wind.length())
	await picture("storm")
	button.call("Calm and clear").pressed.emit()
	await wait(1.5)
	check(game.storm.force == 0.0 and sky.wind.length() < 2.0, "and calm again")
	button.call("Storm in 2 minutes").pressed.emit()
	await wait(1.5)
	check(game.storm.force == 0.0 and game.storm.coming < 3.0, "a storm announces itself %.1f h ahead" % game.storm.coming)
	sky.hours += 2.1
	await wait(1.5)
	check(game.storm.force > 0.9, "and comes")
	button.call("As it comes").pressed.emit()
	await wait(0.3)
	check(sky.forced.is_empty(), "the weather of the world is back")
	game.crafting.put("campfire", game.crafting.beach + Vector3(3, 0, 0), 0.0)
	await wait(0.2)
	for name in Trial.HOURS:
		var before := sky.hours
		button.call(name).pressed.emit()
		await wait(0.3)
		check(sky.hours > before and sky.hours - before <= 24.2, "%s at %.1f h, %.2f of the daylight" % [name, fposmod(sky.hours, 24.0), sky.day_light()])
	check(sky.day_light() < 0.1 and game.crafting.places[-1].fuel > 7.5, "dark at midnight, and the fire still burns")
	var hours := sky.hours
	_press(KEY_F10)
	await wait(0.3)
	check(sky.hours > hours + 23.0, "F10 does the last thing again")
	check(Sight.state(game).test == "Midnight", "and a note tells which it was")


## A note over the menu takes the keys, and gives the menu back.
func _note_over_menu() -> void:
	var live := Live.new()
	game.live = live
	game.add_child(live.annotate)
	# As `main` adds them: the menu hears the keys first.
	game.move_child(live.annotate, game.trial.get_index())
	live.annotate.setup(game)
	game.trial.open(true)
	for step: Array in [[KEY_F8, true, true], [KEY_ESCAPE, false, true], [KEY_ESCAPE, false, false]]:
		_press(step[0])
		await wait(0.4)
		check(live.annotate.visible == step[1] and game.trial.visible == step[2] and get_tree().paused == step[2], "a note over the menu: note %s, menu %s" % [live.annotate.visible, game.trial.visible])
	game.live = null
	live.annotate.queue_free()
	live.free()
