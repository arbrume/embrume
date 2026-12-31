## Looks for fish and deer where they should live, then catches and hunts some.
##
## Run with `-- --new --script=res://checks/wild.gd`; `--pictures=FOLDER` shows them.
extends "res://checks/play.gd"


func _init() -> void:
	called = "wild"
	parts = ["trunks", "waters", "stream", "sea", "biomes", "herd", "hunt"]


## No tree of the world stands in the water of a stream as it is drawn.
func trunks() -> void:
	var points := 0
	var wet := 0
	for line: PackedVector4Array in game.world.streams():
		var shores: PackedVector2Array = game.world.shores(line)
		for k in range(1, line.size() - 1):
			points += 1
			var middle := Vector2(line[k].x, line[k].z)
			var along := (Vector2(line[k + 1].x, line[k + 1].z) - Vector2(line[k - 1].x, line[k - 1].z)).normalized()
			for tree: Vector4 in game.world.trees_near(middle.x, middle.y, 12.0):
				var away := Vector2(tree.x, tree.y) - middle
				var off := along.cross(away)
				wet += int(absf(along.dot(away)) < 1.0 and off > -shores[k].x and off < shores[k].y)
	check(points > 1000 and wet == 0, "%d trees in the water at %d places along the streams" % [wet, points])


## Which kinds the waters of the world hold, without going there.
func waters() -> void:
	var shoals: Shoals = game.shoals
	var random := RandomNumberGenerator.new()
	random.seed = 5
	var found := {"stream": {}, "sea": {}}
	var empty := {"stream": 0, "sea": 0}
	for k in 3000:
		var at := Vector2(random.randf_range(-12900, 12900), random.randf_range(-7000, 7000))
		if k % 3 == 0:
			var line: PackedVector4Array = shoals._lines[random.randi() % shoals._lines.size()]
			var p := line[random.randi() % line.size()]
			at = Vector2(p.x, p.z)
		var here := shoals.water(at.x, at.y)
		if here.is_empty() or here.depth > 60.0:
			continue
		empty[here.water] += int(here.kinds.is_empty() and (here.water == "stream" or here.depth > 1.7))
		for kind: String in here.kinds:
			found[here.water][kind] = found[here.water].get(kind, 0) + 1
	print("      %s, without fish %s" % [found, empty])
	for kind: String in Fish.ALL:
		check(found[Fish.ALL[kind].water].has(kind), "%s lives somewhere" % kind)
	check(empty.stream + empty.sea == 0, "fish in every stream, and in all sea deeper than 1.7 m")


## Goes to a place in the water and stands beside it, looking at it.
func shore(at: Vector3) -> void:
	for reach: float in [3.0, 4.0, 5.0, 7.0, 9.0, 12.0]:
		for k in 16:
			var p := at + Vector3(cos(k * TAU / 16), 0, sin(k * TAU / 16)) * reach
			var y: float = game.world.height(p.x, p.z)
			if y > 0.35 and y < at.y + 2.0 and game.shoals.water(p.x, p.z).is_empty() and game.world.trees_near(p.x, p.z, 2.0).is_empty():
				stand(p)
				look_at_point(at)
				return


func hold(down: bool) -> void:
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) != down:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		Input.parse_input_event(event)


## Casts, waits for the bite, strikes, and lets go whenever the line strains.
func fish_at(at: Vector3, title: String) -> void:
	var player: Player = game.player
	var angling: Angling = game.angling
	player.gain("rod")
	player.take_tool(1)
	await wait(0.3)
	look_at_point(at)
	check(player.offer().get("text", "").begins_with("Cast"), "a cast is offered: %s" % player.offer().get("text", "nothing"))
	var before := angling.landed
	for tries in 4:
		look_at_point(at)
		player.swing()
		var waited := 0.0
		# A fish that swims up slowly bites 12 s late at most.
		while waited < 18.0:
			await get_tree().process_frame
			waited += get_process_delta_time()
			player.stamina = 100.0
			if angling.state == "wait":
				angling._until = minf(angling._until, 2.5)
			elif angling.state == "bite":
				if tries == 0:
					await picture(title + "_bite")
				player.swing()
				break
			elif angling.state == "":
				break
		if angling.state == "fight":
			var seconds := 0.0
			while angling.state == "fight" and seconds < 40.0:
				hold(angling._pull < 0.55)
				await get_tree().process_frame
				seconds += get_process_delta_time()
			hold(false)
			print("      %s after %.0f s" % [game.hud._message.text, seconds])
		if angling.landed > before:
			break
		angling.reel_in()
		await wait(0.2)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	check(angling.landed > before and player.bag.keys().any(func(k: String) -> bool: return Items.ALL[k].get("sort", "") == "fish"), "%s: a fish landed: %s" % [title, player.bag])
	player.gain("rod", -player.bag.get("rod", 0))
	player.bag.clear()


## The fish about are in the water, clear of its bed, and of kinds that live there.
func swimming(water: String) -> void:
	var good := 0
	var count := 0
	for one: Dictionary in game.shoals.fish:
		if one.water != water:
			continue
		count += 1
		var here: Dictionary = game.shoals.water(one.at.x, one.at.z, game.time)
		good += int(not here.is_empty() and one.at.y < here.level + 0.02 and one.at.y > here.level - here.depth - 0.02)
	check(count > 0 and good >= count * 0.9, "%d of %d fish of the %s are in its water" % [good, count, water])


func stream() -> void:
	var shoals: Shoals = game.shoals
	var best := Vector3.INF
	var home: Vector3 = game.crafting.home
	for line: PackedVector4Array in shoals._lines:
		for p in line:
			var here := shoals.water(p.x, p.z)
			if not here.is_empty() and here.water == "stream" and here.depth > 0.3 and p.w > 2.2 and p.y > 1.5 and game.world.trees_near(p.x, p.z, 5.0).size() < 2:
				if Vector2(p.x - home.x, p.z - home.z).length() < Vector2(best.x - home.x, best.z - home.z).length() or best == Vector3.INF:
					best = Vector3(p.x, p.y, p.z)
	check(best != Vector3.INF, "a stream to fish in: %s" % best)
	if best == Vector3.INF:
		return
	shore(best)
	game.sky.hours = 11.0
	await wait(5.0)
	print("      in the stream: ", shoals.water(best.x, best.z))
	swimming("stream")
	await picture("stream")
	await fish_at(best, "stream")


func sea() -> void:
	var here := Vector3.INF
	for k in 40000:
		var p: Vector3 = game.crafting.home + Vector3(cos(k * 2.4), 0, sin(k * 2.4)) * sqrt(k) * 3.0
		if game.world.height(p.x, p.z) < -1.0 and range(8).any(func(a: int) -> bool: return absf(game.world.height(p.x + cos(a * PI / 4) * 12.0, p.z + sin(a * PI / 4) * 12.0) - 1.2) < 0.6):
			here = Vector3(p.x, 0, p.z)
			break
	check(here != Vector3.INF, "deep water close to a shore")
	shore(here)
	await wait(5.0)
	swimming("sea")
	await fish_at(here, "sea")


func biomes() -> void:
	var herds: Herds = game.herds
	var found := {}
	var wrong := 0
	for j in range(-36, 36):
		for i in range(-36, 36):
			var one := herds.herd(Vector2i(i, j))
			if one.is_empty():
				continue
			var biome := Herds.BIOMES[game.world.biome(one.at.x, one.at.z)]
			found.get_or_add(biome, {})[one.kind] = found[biome].get(one.kind, 0) + 1
			wrong += int(not Deer.ALL[one.kind].biomes.has(biome) or game.world.height(one.at.x, one.at.z) < 1.0)
	print("      herds: ", found)
	check(wrong == 0 and found.size() >= 4, "herds in %d biomes, each of a kind that lives there" % found.size())
	var kinds := {}
	for biome: String in found:
		kinds.merge(found[biome])
	check(kinds.size() == Deer.ALL.size(), "every kind has herds: %s" % [kinds.keys()])
	check(herds.herd(Vector2i(3, 3)) == herds.herd(Vector2i(3, 3)), "a cell always holds the same herd")


func herd() -> void:
	var herds: Herds = game.herds
	var player: Player = game.player
	var near := {}
	var home: Vector3 = game.crafting.home * Vector3(1, 0, 1)
	for j in range(-30, 30):
		for i in range(-30, 30):
			var one := herds.herd(Vector2i(i, j))
			if not one.is_empty() and one.count > 2 and game.world.trees_near(one.at.x, one.at.z, 25.0).size() < 12:
				if near.is_empty() or one.at.distance_to(home) < near.at.distance_to(home):
					near = one
	stand(near.at + Vector3(60, 0, 0))
	await wait(4.0)
	var here := herds.deer.filter(func(d: Dictionary) -> bool: return Vector2(d.at.x - near.at.x, d.at.z - near.at.z).length() < 60.0)
	check(here.size() >= 2, "a herd of %d %s shows up" % [here.size(), near.kind])
	if here.is_empty():
		return
	check(here.all(func(d: Dictionary) -> bool: return absf(d.at.y - game.world.height(d.at.x, d.at.z)) < 0.4), "their feet are on the ground")
	look_at_point(here[0].at + Vector3(0, 0.8, 0))
	await picture("herd")
	stand(here[0].at + Vector3(9, 0, 0))
	look_at_point(here[0].at + Vector3(0, 0.8, 0))
	await wait(0.9)
	check(here.any(func(d: Dictionary) -> bool: return d.mood == "flee"), "they flee from somebody 9 m away")
	await picture("flee")
	await wait(6.0)
	var off: float = here[0].at.distance_to(player.position)
	check(off > 25.0, "and are %.0f m away 7 s later" % off)


func hunt() -> void:
	var player: Player = game.player
	var herds: Herds = game.herds
	stand(clearing(9.0))
	player.gain("spear")
	player.take_tool(2)
	var one := herds.add("roe_deer", player.position + Vector3(7, 0, 0), true)
	look_at_point(one.at + Vector3(0, 0.75, 0))
	player.advance(0.0)
	player.swing()
	# It must not notice the arm that is drawn back.
	for k in 6:
		await wait(0.1)
		one.fear = 0.0
	check(not player.has("spear"), "the spear leaves the hand")
	await wait(1.2)
	check(one.mood == "dead", "a spear thrown from 7 m brings down a roe deer")
	stand(one.at + Vector3(-1.5, 0, 0))
	look_at_point(one.at + Vector3(0, 0.3, 0))
	await wait(1.0)
	await picture("down")
	for k in 3:
		look_at_point(one.at + Vector3(0, 0.3, 0) if k < 2 else herds._spears[0].at if not herds._spears.is_empty() else one.at)
		var offer := player.offer()
		if offer.has("act"):
			print("      ", offer.text)
			offer.act.call()
	check(player.has("venison", 5) and player.has("hide") and player.has("spear"), "meat, hide and the spear: %s" % player.bag)
