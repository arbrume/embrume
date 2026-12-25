## Plays through the game by itself: walking, gathering, felling, crafting, sailing, saving.
##
## Run with `-- --new --script=res://checks/play.gd`; add `--pictures=FOLDER` to see it, and
## `--parts=walk,gather,fell` or `--parts=build,sail,save` to play a part of it.
extends Node

var game: Node
var failures := 0
var called := "play"
var folder := ""
var parts: PackedStringArray = ["walk", "gather", "fell", "build", "sail", "save"]


func run(main: Node) -> void:
	game = main
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--pictures="):
			folder = argument.trim_prefix("--pictures=")
		elif argument.begins_with("--parts="):
			parts = argument.trim_prefix("--parts=").split(",")
	Saving.path = "user://check-%d.json" % OS.get_process_id()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await wait(1.0)
	for part in parts:
		await call(part)
	print("%s: %s" % [called, "all good" if failures == 0 else "%d failures" % failures])
	DirAccess.remove_absolute(Saving.path)
	get_tree().quit(mini(failures, 1))


func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func check(good: bool, what: String) -> void:
	print("%s  %s" % ["ok  " if good else "FAIL", what])
	failures += int(not good)


func picture(title: String) -> void:
	if folder != "":
		while not get_tree().paused and not game.landscape.forest.settled():
			await get_tree().process_frame
		await wait(0.5)
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [folder, title])


func recipe(key: String) -> Dictionary:
	return Items.RECIPES.filter(func(r: Dictionary) -> bool: return r.key == key)[0]


## Sets the castaway down at a place, on the ground or the floor there.
func stand(at: Vector3) -> void:
	at.y = game.crafting.building.stand(at, game.world.height(at.x, at.z))
	game.player.position = at
	game.player.velocity = Vector3.ZERO


## Level, open ground without a trunk within `room` meters, the best about the first beach.
func clearing(room: float) -> Vector3:
	var best := Vector3.INF
	var score := INF
	for k in 30000:
		var p: Vector3 = game.crafting.home + Vector3(cos(k * 2.4), 0, sin(k * 2.4)) * sqrt(k) * 8.0
		p.y = game.world.height(p.x, p.z)
		if p.y < 2.2 or p.y > 80.0 or game.world.normal(p.x, p.z).y < 0.98 or game.world.ground(p.x, p.z).w > 8.0:
			continue
		var steep := 0.0
		for j in 8:
			steep = maxf(steep, absf(game.world.height(p.x + cos(j * TAU / 8) * room, p.z + sin(j * TAU / 8) * room) - p.y))
		var trees: int = game.world.trees_near(p.x, p.z, room).size()
		if steep + trees * 3.0 < score:
			score = steep + trees * 3.0
			best = p
	return best


func look_at_point(at: Vector3) -> void:
	var player: Player = game.player
	# The camera moves as it turns: aim again from where it comes to be.
	for k in 6:
		var to: Vector3 = at - (player.position + Vector3(0, Player.EYES, 0) if k == 0 else game.camera.global_position)
		player.yaw = atan2(-to.x, -to.z)
		player.pitch = atan2(to.y, Vector2(to.x, to.z).length())
		player.advance(0.0)


func walk() -> void:
	var player: Player = game.player
	var start := player.position
	await picture("beach")
	Input.action_press("forward")
	await wait(3.0)
	Input.action_release("forward")
	var way := Vector2(player.position.x - start.x, player.position.z - start.z).length()
	check(way > 2.0 and way < 9.0, "walked %.1f m in 3 s from %s" % [way, start])
	check(absf(player.position.y - game.world.height(player.position.x, player.position.z)) < 0.6 or player.swimming, "feet on the ground")


func gather() -> void:
	var player: Player = game.player
	var got := 0
	for k in 12:
		var cells: Array = game.gathering._shown.keys()
		if cells.is_empty():
			break
		var at: Vector3 = game.gathering._shown[cells[k % cells.size()]].global_position
		player.position = at + Vector3(0.8, 0, 0.5)
		player.position.y = game.world.height(player.position.x, player.position.z)
		look_at_point(at + Vector3(0, 0.1, 0))
		await wait(0.1)
		var offer := player.offer()
		if offer.has("act") and offer.text.begins_with("Take"):
			offer.act.call()
			got += 1
	check(got >= 8, "gathered %d things of 12: %s" % [got, player.bag])


func fell() -> void:
	var player: Player = game.player
	for key: String in ["stick", "flint", "rope"]:
		player.gain(key, 1)
	game.crafting.make(recipe("axe"))
	check(player.has("axe"), "made an axe")
	var tree: Variant = null
	for reach: float in [30.0, 80.0, 200.0, 500.0]:
		for t: Vector4 in game.world.trees_near(player.position.x, player.position.z, reach):
			if t.z > 9.0 and (tree == null or t.z > tree.z):
				tree = t
		if tree != null:
			break
	check(tree != null, "found a tree to fell")
	if tree == null:
		return
	var foot := Vector3(tree.x, game.world.height(tree.x, tree.y), tree.y)
	player.position = foot + Vector3(1.6, 0, 0.6)
	player.position.y = game.world.height(player.position.x, player.position.z)
	look_at_point(foot + Vector3(0, 1.3, 0))
	await wait(0.5)
	print("      ", player.offer().get("text", "nothing"))
	var blows := 0
	while game.woods.felled.is_empty() and blows < 70:
		player.stamina = 100.0
		player.swing()
		blows += 1
		await wait(0.2)
		player._swing = 0.0
	check(not game.woods.felled.is_empty(), "felled after %d blows" % blows)
	player.position += Vector3(7, 0, 5)
	look_at_point(foot + Vector3(0, 4, 0))
	await wait(1.6)
	await picture("falling")
	for k in 40:
		if game.woods.trunks.is_empty():
			await wait(0.5)
	check(game.woods.trunks.size() == 1, "a trunk lies on the ground")
	if game.woods.trunks.size() == 1:
		var trunk: Dictionary = game.woods.trunks[0]
		player.position = trunk.node.global_position + trunk.way.cross(Vector3.UP) * 4.0
		player.position.y = game.world.height(player.position.x, player.position.z)
		look_at_point(trunk.node.global_position)
	await wait(0.3)
	await picture("trunk")
	check(not Array(game.world.trees_near(foot.x, foot.z, 0.5)).any(func(t: Vector4) -> bool: return t.w == tree.w), "the felled tree is gone")


func build() -> void:
	var player: Player = game.player
	player.position = game.crafting.home
	for need: String in ["stick", "stone", "rope", "fibre", "cloth"]:
		player.gain(need, 60)
	game.crafting.make(recipe("shelter"))
	player.position += Vector3(4, 0, 0)
	player.position.y = game.world.height(player.position.x, player.position.z)
	# The hour comes first: a fire burns down with the clock.
	game.sky.hours = 21.6
	await wait(0.1)
	game.crafting.make(recipe("campfire"))
	check(game.crafting.places.size() == 2, "built a shelter and a fire")
	player.position += Vector3(0, 0, 4.5)
	look_at_point(game.crafting.places[1].node.global_position + Vector3(-2, 0.6, 0))
	await wait(2.0)
	await picture("camp")
	player.position = game.crafting.home
	game.crafting.sleep()
	check(absf(fposmod(game.sky.hours, 24.0) - 7.0) < 0.2, "slept until seven")
	game.hud.open_bag(true)
	await picture("bag")
	game.hud.open_bag(false)
	game.hud.open_map(true)
	await picture("map")
	game.hud.open_map(false)
	game.menu.open(true)
	await picture("menu")
	game.menu.open(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## The nearest water deep enough for a hull, from where the game begins.
func water() -> Vector3:
	var home: Vector3 = game.crafting.home
	for reach in range(4, 200, 4):
		for a in 32:
			var at := home + Vector3(cos(a * TAU / 32), 0, sin(a * TAU / 32)) * reach
			if game.landscape.depth(at.x, at.z) > 1.2:
				return at
	return Vector3.INF


## Launches every boat from the shore, then sails them side by side on open water.
func sail() -> void:
	var player: Player = game.player
	var near := water()
	check(near != Vector3.INF, "water near the first beach")
	var toward: Vector3 = ((near - game.crafting.home) * Vector3(1, 0, 1)).normalized()
	var wind: Vector2 = game.sky.wind.normalized()
	var out := near
	for reach in range(100, 3000, 50):
		out = near + toward * reach
		if game.landscape.depth(out.x, out.z) > 12.0:
			break
	for kind: String in Boat.KINDS:
		var recipe: Dictionary = recipe(kind)
		player.position = near - toward * 4.0
		player.position.y = game.world.height(player.position.x, player.position.z)
		player.yaw = atan2(-toward.x, -toward.z)
		for k in 3:
			game.woods.lay(1, 0.6, 26.0, player.position - toward * (4.0 + k), Vector3(toward.z, 0, -toward.x))
		var before: int = game.crafting.boats.size()
		var problem: String = game.crafting.can_make(recipe)
		game.crafting.make(recipe)
		check(game.crafting.boats.size() == before + 1, "%s launched %s" % [kind, problem])
		await wait(1.5)
		await picture(kind + "_shore")
		if game.crafting.boats.size() > before:
			# Bow across the wind.
			var boat: Boat = game.crafting.boats[-1]
			var at := out + Vector3(before * 14.0, 0.5 - out.y, before * 14.0)
			boat.global_transform = Transform3D(Basis(Vector3.UP, atan2(wind.y, -wind.x) + 0.35), at)
			boat.linear_velocity = Vector3.ZERO
			boat.angular_velocity = Vector3.ZERO
	var worst := {}
	var boats: Array[Boat] = game.crafting.boats
	player.board(boats[-1])
	for k in 30:
		await wait(0.5)
		player.stamina = 80.0
		for boat in boats:
			boat.load_mass = 90.0
			boat.sail = minf(k * 0.2, 1.0)
			boat.paddle = 1.0 if boat.kind == "dugout" else 0.0
			worst[boat.kind] = maxf(worst.get(boat.kind, 0.0), rad_to_deg(boat.global_basis.y.angle_to(Vector3.UP)))
	print("      wind %.1f m/s, sea %.2f m" % [game.sky.wind.length(), game.landscape.sea.significant_height()])
	for boat in boats:
		var state := "%s: %.1f knots, wind at %.0f degrees, tilt up to %.0f degrees, %.0f kg of water, at %.2f m" % [
			boat.kind, boat.speed_knots(), boat.wind_angle(), worst[boat.kind], boat.bilge, boat.global_position.y]
		check(worst[boat.kind] < 45.0 and absf(boat.global_position.y) < 2.0 and boat.speed_knots() > 0.3 and boat.speed_knots() < 14.0, state)
	for boat in boats:
		player.board(boat)
		await wait(0.6)
		await picture(boat.kind + "_sea")


func save() -> void:
	var player: Player = game.player
	player.board(game.crafting.boats[-1])
	await wait(0.5)
	check(Saving.write(game), "the game was saved")
	check(player.boat != null, "still aboard after saving")
	var state: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Saving.path))
	check(state.boats.size() == 3 and state.felled.size() == game.woods.felled.size() and state.places.size() == 2 and state.who == player.body.who, "the save holds boats, stump and camp")
	check(Saving.read(game) and game.crafting.boats.size() == 6, "the save is read back, beside what is there")
