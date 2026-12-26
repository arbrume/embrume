## Builds a hut piece by piece as a player would, furnishes it, lives in it, takes it down.
##
## Run with `-- --new --script=res://checks/build.gd`; `--pictures=FOLDER` shows it.
extends "res://checks/play.gd"

var builder: Builder
var building: Building
var spot := Vector3.ZERO


func _init() -> void:
	called = "build"
	parts = ["refuse", "hut", "live_in", "furnish", "keep", "fall"]


func run(main: Node) -> void:
	builder = main.builder
	building = main.crafting.building
	main.sky.hours = 10.0
	await super(main)


func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	builder.handle(event)


func click(button: MouseButton) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = true
	builder.handle(event)


func stock() -> void:
	var player: Player = game.player
	for need: String in ["stick", "stone", "rope", "fibre"]:
		player.bag[need] = 400
	if game.woods.near(player.position).size() < 3:
		for k in 5:
			game.woods.lay(Pieces.OAK, 0.4, 14.0, spot + Vector3(-9.0 - k, 0, -6.0), Vector3(0, 0, 1))


func refuse() -> void:
	var player: Player = game.player
	spot = clearing(9.0)
	print("      the clearing: %s, %d trees within 9 m" % [spot, game.world.trees_near(spot.x, spot.z, 9.0).size()])
	stand(spot)
	builder.open(true)
	builder.pick("floor")
	look_at_point(spot + Vector3(0, 0, 3))
	click(MOUSE_BUTTON_LEFT)
	check(building.houses.is_empty() and builder.words()[3].begins_with("timber"), "no floor without trunks: %s" % builder.words()[3])
	stock()
	builder.pick("wall")
	click(MOUSE_BUTTON_LEFT)
	check(building.houses.is_empty() and builder.words()[3] != "", "no wall without a floor: %s" % builder.words()[3])
	builder.pick("floor")
	click(MOUSE_BUTTON_LEFT)
	check(building.houses.size() == 1, "the first floor is laid")
	key(KEY_2)
	check(builder.kind() == "campfire", "2 turns to the fires")
	click(MOUSE_BUTTON_WHEEL_DOWN)
	check(builder.kind() == "spit", "the wheel turns to the next one")


## Looks at a slot of the hut from some side of it and builds there, turning the piece as needed.
func join(kind: String, cell: Vector3i, turn: int, from: Vector3) -> bool:
	var frame: Transform3D = building.houses[0].frame
	var at: Vector3 = frame * Pieces.frame(kind, cell, turn) * Pieces.middle(kind)
	stand(at + frame.basis * from)
	stock()
	look_at_point(at)
	builder.pick(kind)
	var slot := Pieces.slots(kind, cell, turn)[0]
	for t in 4:
		builder._turn = t
		builder.follow()
		var plan := builder._plan
		if plan.has("cell") and Pieces.slots(kind, plan.cell, plan.turn)[0] == slot and (Pieces.ALL[kind].on == "edge" and kind != "gable" or plan.turn == turn):
			break
	click(MOUSE_BUTTON_LEFT)
	if building.houses[0].slots.has(slot):
		return true
	print("      not there: %s %s %d: %s" % [kind, cell, turn, builder._plan])
	return false


func hut() -> void:
	var out := Vector3(0, 0, 3.4)
	var plan := [["floor", 0, 0, 1, 0, out], ["wall", 0, 0, 0, 0, -out], ["wall", 0, 0, 0, 1, Vector3(-3, 0, 0)], ["wattle", 0, 0, 1, 1, Vector3(-3, 0, 0)],
		["wall", 1, 0, 0, 1, Vector3(3, 0, 0)], ["window", 1, 0, 1, 1, Vector3(3, 0, 0)], ["doorway", 0, 0, 2, 0, out],
		["roof", 0, 2, 1, 0, Vector3(0, 0, 4)], ["roof", 0, 2, 0, 2, Vector3(0, 0, -4)],
		["gable", 0, 2, 0, 1, Vector3(-3.4, 0, 0)], ["gable", 0, 2, 1, 3, Vector3(-3.4, 0, 0)], ["gable", 1, 2, 0, 1, Vector3(3.4, 0, 0)], ["gable", 1, 2, 1, 3, Vector3(3.4, 0, 0)]]
	var built := 0
	for p: Array in plan:
		built += int(join(p[0], Vector3i(p[1], p[2], p[3]), p[4], p[5]))
		await get_tree().process_frame
	check(built == plan.size(), "%d of %d pieces joined where they were aimed" % [built, plan.size()])
	var frame: Transform3D = building.houses[0].frame
	stand(frame * Vector3(4.5, 0, 6.5))
	look_at_point(frame * Vector3(0, 1.4, 1))
	builder.pick("stairs")
	await picture("build_bar")
	builder.open(false)
	await picture("hut")


func hold(action: String, seconds: float) -> void:
	Input.action_press(action)
	await wait(seconds)
	Input.action_release(action)


func live_in() -> void:
	var player: Player = game.player
	var frame: Transform3D = building.houses[0].frame
	var door := frame * Vector3(0, 1.2, 3)
	player.bag.clear()
	stand(frame * Vector3(0, 0, 5.2))
	look_at_point(door)
	await hold("forward", 1.8)
	var local := frame.affine_inverse() * player.position
	check(local.z > 3.0, "the closed door holds: %.2f m from it" % (local.z - 3.0))
	look_at_point(door)
	var offer := player.offer()
	check(offer.get("text", "") == "Open the door", "the door can be opened: %s" % offer.get("text", "nothing"))
	if offer.has("act"):
		offer.act.call()
	look_at_point(frame * Vector3(0, 1.4, 0))
	await hold("forward", 1.7)
	local = frame.affine_inverse() * player.position
	check(local.z < 2.9 and absf(local.y) < 0.1, "walked in, onto the floor: %s" % local)
	await hold("forward", 2.0)
	local = frame.affine_inverse() * player.position
	check(local.z > -0.9, "the back wall holds: %s" % local)
	var cover := building.cover(player.position)
	check(cover.roof and cover.walls > 0.7, "a roof, and walls on %.0f %% of the sides" % (cover.walls * 100.0))
	check(not building.cover(frame * Vector3(8, 0, 1)).roof, "no roof outside")
	game.sky.here.rain = 5.0
	stand(frame * Vector3(0.3, 0, 1.0))
	look_at_point(frame * Vector3(0, 1.5, 6))
	await picture("inside")


func furnish() -> void:
	var player: Player = game.player
	var frame: Transform3D = building.houses[0].frame
	builder.open(true)
	builder._turn = 0
	var missing := []
	var kinds := Furniture.ALL.keys()
	kinds.erase("bed")
	for first: String in ["loom", "chest", "workbench"]:
		kinds.erase(first)
		kinds.push_front(first)
	for k in kinds.size():
		var at := Vector3.ZERO
		var before: int = game.crafting.places.size()
		# Trunks and rocks are in the way here and there: the next place may be free.
		for tries in 40:
			at = frame * Vector3(4.5 + 1.3 * (tries % 8), 0, -4.0 + 1.3 * (tries / 8))
			at.y = game.world.height(at.x, at.z)
			stand(at + frame.basis * Vector3(0, 0, 2.6))
			stock()
			look_at_point(at)
			builder.pick(kinds[k])
			builder.follow()
			if builder.words()[3] == "":
				break
		click(MOUSE_BUTTON_LEFT)
		if game.crafting.places.size() == before:
			missing.append("%s: %s" % [kinds[k], builder.words()[3]])
			game.crafting.put(kinds[k], at, 0.0)
		await get_tree().process_frame
	check(missing.is_empty(), "every thing stands %s" % [missing])
	stand(frame * Vector3(0, 0, 1.6))
	look_at_point(frame * Vector3(0.2, 0.0, 0.0))
	builder.pick("bed")
	click(MOUSE_BUTTON_LEFT)
	var bed: Dictionary = game.crafting.places[-1]
	check(bed.kind == "bed" and absf(bed.node.global_position.y - frame.origin.y) < 0.05, "a bed on the floor of the hut %s" % builder.words()[3])
	builder.open(false)
	stand(frame * Vector3(10.0, 0, 10.5))
	look_at_point(frame * Vector3(9.0, 0.3, 0))
	await picture("camp")
	var fire := place("campfire")
	var was: float = fire.fuel
	game.sky.hours += 2.0
	await wait(0.2)
	check(fire.fuel < was - 1.9 and fire.fuel > 0.0, "the fire burns down: %.1f to %.1f h" % [was, fire.fuel])
	game.crafting.feed(fire)
	check(fire.fuel > was - 1.0, "sticks feed it")
	game.sky.hours += 30.0
	await wait(0.2)
	check(fire.fuel == 0.0 and not fire.node.get_node("burning").visible, "without sticks it goes out")
	stand(fire.node.global_position + Vector3(0, 0, 1.2))
	for p: Dictionary in game.crafting.places:
		if p.has("fuel") and p != fire:
			p.fuel = 0.0
	check(game.crafting.fire_heat(player.position) == 0.0, "a dead fire does not warm")
	game.crafting.feed(fire)
	check(game.crafting.fire_heat(player.position) > 0.9, "a fed one does")
	var chest := place("chest")
	game.hud.open_store(chest)
	await wait(0.2)
	var ropes: int = player.bag.rope
	game.hud.bag.press("rope")
	await wait(0.2)
	check(chest.store.get("rope", 0) > 200 and player.bag.get("rope", 0) < 200, "rope goes into the chest up to its room: %s" % chest.store)
	await picture("store")
	game.hud.bag.press("rope", true)
	check(not chest.store.has("rope") and player.bag.rope == ropes, "and back into the bag")
	chest.store = {"stone": 7}
	var rack := place("wood_rack")
	game.hud.open_store(rack)
	await wait(0.1)
	check(not game.hud.bag.press("stone") and game.hud.bag.press("stick"), "the wood rack takes sticks, not stones")
	game.hud.open_bag(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for made: Array in [["tanning_frame", "leather", {"hide": 2}], ["workbench", "coat", {"leather": 2}], ["smoking_rack", "smoked_venison", {"venison": 1}], ["spit", "cooked_fish", {"trout": 1}]]:
		stand(place(made[0]).node.global_position + Vector3(0, 0, 1.4))
		if place(made[0]).has("fuel"):
			place(made[0]).fuel = 5.0
		for item: String in made[2]:
			player.gain(item, made[2][item])
		game.crafting.make(recipe(made[1]))
		check(player.has(made[1]), "%s made at the %s" % [made[1], made[0]])
	# At the spit, only food comes out one portion larger.
	stand(place("spit").node.global_position + Vector3(0, 0, 1.4))
	for made: Array in [["cooked_venison", 2, {"venison": 1}], ["salve", 2, {"tar": 1, "fat": 2}], ["draught", 1, {"bark": 2, "coconut": 1}]]:
		player.bag.erase(made[0])
		for item: String in made[2]:
			player.gain(item, made[2][item])
		game.crafting.make(recipe(made[0]))
		check(player.bag.get(made[0], 0) == made[1], "%d %s at the spit, not %d" % [made[1], made[0], player.bag.get(made[0], 0)])
	game.sky.hours = floorf(game.sky.hours / 24.0) * 24.0 + 22.0
	var rest: Dictionary = game.crafting.offer(place("bed"))
	check(rest.text.begins_with("Sleep") and rest.has("act"), "one can sleep in the bed: %s" % rest.text)
	rest.act.call()
	await wait(0.5)
	check(game.player.lying != null and game.player.busy, "the castaway lies down")
	await wait(Resting.OPEN + 0.5)
	check(game.player.lying == null and not game.player.busy, "and is up again")
	check(absf(fposmod(game.sky.hours, 24.0) - 7.0) < 0.5, "in the morning: %.1f h" % fposmod(game.sky.hours, 24.0))


func place(kind: String) -> Dictionary:
	return game.crafting.places.filter(func(p: Dictionary) -> bool: return p.kind == kind)[0]


func shape() -> String:
	return JSON.stringify(building.written()[0].pieces)


func keep() -> void:
	var player: Player = game.player
	var before := shape()
	var things: int = game.crafting.places.size()
	place("hearth").fuel = 7.5
	check(Saving.write(game), "the game was saved")
	for p: Dictionary in game.crafting.places.duplicate():
		game.crafting.take_away(p)
	building.remove(building.houses[0].pieces.values()[0])
	while not building.houses.is_empty():
		building.remove(building.houses[0].pieces.values()[0])
	player.bag.clear()
	check(Saving.read(game) and building.houses.size() == 1 and shape() == before, "the hut is read back, its door open")
	check(game.crafting.places.size() == things and absf(place("hearth").fuel - 7.5) < 0.01 and place("chest").store.get("stone", 0) == 7, "so are fires and stores")
	var state: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Saving.path))
	for new: String in ["houses", "tool", "lesson", "killed"]:
		state.erase(new)
	state.places = [{kind = "campfire", at = state.places[0].at, yaw = 0.0}]
	var old := Saving.path + ".early"
	var file := FileAccess.open(old, FileAccess.WRITE)
	file.store_string(JSON.stringify(state))
	file.close()
	check(Saving.read(game, old) and game.crafting.places[-1].fuel > 0.0 and game.tutorial.step == -1, "a save from before the buildings still loads")
	DirAccess.remove_absolute(old)


func fall() -> void:
	var house: Dictionary = building.houses[0]
	var frame: Transform3D = house.frame
	stand(frame * Vector3(-3.0, 0, 0))
	look_at_point(frame * Vector3(-1, 1.2, 0))
	var count: int = house.pieces.size()
	builder.remove()
	check(house.pieces.size() < count and not house.slots.has(Pieces.slots("wall", Vector3i(0, 0, 0), 1)[0]), "X takes down the wall one looks at: %d of %d pieces left" % [house.pieces.size(), count])
	for name: String in house.pieces.keys():
		if house.pieces.has(name) and Pieces.ALL[house.pieces[name].kind].on == "edge" and house.pieces[name].cell.y == 0:
			building.remove(house.pieces[name])
	check(house.pieces.values().all(func(p: Dictionary) -> bool: return p.kind == "floor"), "roofs and gables come down with the walls")
