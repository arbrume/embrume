## Dies on land, at sea and under a roof, finds what was carried again, and wakes where one should.
##
## Run with `-- --new --script=res://checks/dying.gd`; `--pictures=FOLDER` shows the bundles.
extends "res://checks/play.gd"


func _init() -> void:
	called = "dying"
	parts = ["ashore", "asea", "seam", "awkward", "beds", "kept"]


func load_bag() -> Dictionary:
	var player: Player = game.player
	player.bag.clear()
	for item: Array in [["axe", 1], ["coat", 1], ["rope", 7], ["stick", 12]]:
		player.gain(item[0], item[1])
	return player.bag.duplicate()


## Whether a walker, or a swimmer, can come close to a bundle and take it.
func reachable(m: Dictionary) -> bool:
	for k in 16:
		var at: Vector3 = m.at + Vector3(cos(k * TAU / 16), 0, sin(k * TAU / 16)) * 1.5
		stand(at)
		if m.afloat:
			game.player.position.y = -1.42
		look_at_point(m.node.global_position + Vector3(0, 0.35, 0))
		if game.player.offer().get("text", "").begins_with("Take back"):
			return true
	return false


func ashore() -> void:
	var player: Player = game.player
	var spot := clearing(5.0)
	stand(spot)
	var had := load_bag()
	game.sky.hours = 34.0
	player.ail(500.0, "cold")
	check(player.bag.is_empty() and player.health > 0.0, "the bag is gone, the castaway lives")
	check(player.position.distance_to(game.crafting.beach) < 0.1, "and wakes on the first beach")
	check(game.fallen.markers.size() == 1, "one bundle is left")
	var m: Dictionary = game.fallen.markers[0]
	check(m.bag == had and m.day == 2 and m.at.distance_to(spot) < 3.0, "with all that was carried, %.1f m from the death, day %d" % [m.at.distance_to(spot), m.day])
	player.ail(500.0, "hunger")
	check(game.fallen.markers.size() == 1, "an empty bag leaves none")
	await picture("wakes")
	await wait(Passing.LONG)
	stand(m.at + Vector3(2.2, 0, 1.2))
	look_at_point(m.at + Vector3(0, 0.6, 0))
	await wait(0.5)
	game.hud.open_map(true)
	await picture("map")
	game.hud.open_map(false)
	stand(spot + Vector3(12, 0, 0))
	load_bag()
	player.ail(500.0, "a fall")
	check(game.fallen.markers.size() == 2, "a second death leaves a second one")
	check(reachable(m), "one can get at the first")
	player.gain("stone", 2)
	player.warmth = 50.0
	var offer := player.offer()
	offer.act.call()
	check(player.bag.get("axe", 0) == 1 and player.bag.get("rope", 0) == 7 and player.bag.stone == 2, "all of it is back: %s" % player.bag)
	check(game.fallen.markers.size() == 1 and player.heart > 60.0, "the cairn is gone, and helps for %.0f s" % player.heart)
	await wait(0.3)
	var warm := player.felt
	player.heart = 0.0
	await wait(0.3)
	check(warm > player.felt + 5.0, "felt %.0f °C with the help, %.0f °C without" % [warm, player.felt])


func asea() -> void:
	var player: Player = game.player
	var near := water()
	var out: Vector3 = near + ((near - game.crafting.home) * Vector3(1, 0, 1)).normalized() * 60.0
	player.position = Vector3(out.x, -1.4, out.z)
	load_bag()
	player.ail(500.0, "drowning")
	var m: Dictionary = game.fallen.markers[-1]
	check(m.afloat and Vector2(m.at.x - out.x, m.at.z - out.z).length() < 3.0, "at sea the bundle floats")
	await wait(Passing.LONG)
	check(reachable(m), "a swimmer can take it")
	player.position = m.at + Vector3(2.4, -1.42, 1.0)
	look_at_point(m.node.global_position + Vector3(0, 0.4, 0))
	await wait(0.4)
	await picture("floats")
	var was: Vector3 = m.at
	game.sky.hours += 0.5
	await wait(0.2)
	check(m.at.distance_to(was) > 5.0, "it drifts %.0f m in half an hour" % m.at.distance_to(was))
	for k in 60:
		game.sky.hours += 1.0
		await get_tree().process_frame
	check(not m.afloat and game.world.height(m.at.x, m.at.z) > 0.2, "and lands at %s" % m.at)
	check(reachable(m), "where one can take it")


## Dies at sea a few steps from the seam of the map: the bundle is seen from both sides, and drifts across.
func seam() -> void:
	var player: Player = game.player
	var half := EmbrumeWorld.size().x * 0.5
	player.position = Vector3(half - 1.0, -1.4, -4700.0)
	var had := load_bag()
	player.ail(500.0, "drowning")
	var m: Dictionary = game.fallen.markers[-1]
	check(m.afloat and absf(EmbrumeWorld.gap(m.at.x, half)) < 4.0, "near the seam the bundle floats at %s" % m.at)
	await wait(Passing.LONG)
	m.at = Vector3(half - 1.0, 0, -4700.0)
	m.aim = Crossing.true_place(Vector3(half + 400.0, 0, -4700.0))
	for side: float in [half - 3.0, 3.0 - half]:
		player.position = Vector3(side, -1.42, -4699.0)
		player.advance(0.0)
		await wait(0.3)
		look_at_point(m.node.global_position + Vector3(0, 0.35, 0))
		check(m.node.global_position.distance_to(player.position) < 8.0, "from x = %.0f it lies %.1f m away" % [player.position.x, m.node.global_position.distance_to(player.position)])
		check(player.offer().get("text", "").begins_with("Take back"), "and can be taken")
	await picture("seam")
	var was: Vector3 = m.at
	for k in 4:
		game.sky.hours += 0.25
		await wait(0.2)
	check(m.at.x < 0.0 and absf(EmbrumeWorld.gap(m.at.x, was.x)) < 40.0, "it drifts across, %.0f m in an hour, to x = %.0f" % [absf(EmbrumeWorld.gap(m.at.x, was.x)), m.at.x])
	player.position = Vector3(half - 1.0, -1.42, -4700.0)
	player.bag.clear()
	game.fallen.take(m, player)
	check(player.bag == had, "with all that was carried")


## Deaths in a hundred places of every sort, all with a bundle that one can get at.
func awkward() -> void:
	var fallen: Fallen = game.fallen
	fallen.restore([])
	var random := RandomNumberGenerator.new()
	random.seed = 11
	var steep := 0
	var lost := []
	while fallen.markers.size() < 100:
		var at := Vector3(random.randf_range(-7000, 7000), 0, random.randf_range(-7000, 7000))
		at.y = game.world.height(at.x, at.z)
		# Half of them on slopes, along shores and among trees.
		if at.y < -40.0 or fallen.markers.size() % 2 == 0 and game.world.normal(at.x, at.z).y > 0.75 and absf(at.y) > 2.0:
			continue
		steep += int(game.world.normal(at.x, at.z).y < 0.75)
		fallen.leave(at, {"axe": 1}, 9.0)
	for pass_of in 2:
		for m in fallen.markers:
			# Rocks and trunks are known only close by.
			game.player.position = m.at
			await get_tree().process_frame
			if not reachable(m):
				lost.append(m.at)
		for k in 40:
			game.sky.hours += 24.0
			await get_tree().process_frame
	check(lost.is_empty(), "every one of 100 can be got at, %d from steep places, before and after drifting: %s" % [steep, lost])
	var left := fallen.markers.filter(func(m: Dictionary) -> bool: return m.afloat).size()
	print("      %d still float under cliffs or far out" % left)
	fallen.restore([])


func beds() -> void:
	var player: Player = game.player
	var crafting: Crafting = game.crafting
	var spot := clearing(5.0)
	var hut := crafting.put("shelter", spot, 0.0)
	crafting.beach = game._beach
	stand(spot + Vector3(30, 0, 0))
	player.ail(500.0, "cold")
	check(player.position.distance_to(spot) < 2.0, "wakes in the lean-to")
	await wait(Passing.LONG)
	stand(game._beach)
	game.sky.hours = 38.0
	var m: Dictionary = game.fallen.leave(game._beach + Vector3(0, 0, 2.5), {"axe": 1}, 30.0)
	look_at_point(m.at + Vector3(0, 0.6, 0))
	await wait(0.5)
	await picture("cairn")
	game.fallen.restore([])
	var second := crafting.put("shelter", spot + Vector3(15, 0, 0), 0.0)
	player.ail(500.0, "cold")
	check(player.position.distance_to(second.node.global_position) < 2.0, "in the last one built")
	crafting.take_away(second)
	player.ail(500.0, "cold")
	check(player.position.distance_to(spot) < 2.0, "in the first again once the last is gone")
	crafting.take_away(hut)
	player.ail(500.0, "cold")
	check(player.position.distance_to(crafting.beach) < 0.1, "and on the beach once both are")


func kept() -> void:
	var player: Player = game.player
	stand(clearing(5.0))
	load_bag()
	player.ail(500.0, "cold")
	player.heart = 100.0
	var before := JSON.stringify(game.fallen.written())
	check(Saving.write(game), "the game was saved")
	game.fallen.restore([])
	player.heart = 0.0
	check(Saving.read(game) and JSON.stringify(game.fallen.written()) == before and player.heart > 90.0, "bundles and help are read back")
	var state: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Saving.path))
	for new: String in ["fallen", "heart"]:
		state.erase(new)
	var file := FileAccess.open(Saving.path, FileAccess.WRITE)
	file.store_string(JSON.stringify(state))
	file.close()
	check(Saving.read(game) and game.fallen.markers.is_empty(), "a save from before them still loads")
