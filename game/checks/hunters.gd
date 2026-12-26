## Puts wolves and sabre-toothed cats before a castaway, and looks at what they do.
##
## Run with `-- --new --script=res://checks/hunters.gd`; `--pictures=FOLDER` shows them,
## `--parts=homes,day` plays a part.
extends "res://checks/bears.gd"

var _wolves: Wolves
var _cats: SabreCats
var _mammoths: Mammoths


func _init() -> void:
	called = "hunters"
	parts = ["homes", "streamed", "day", "night", "facing", "fire", "losses", "stalked", "seen", "dodged", "dead", "herd", "cost"]


func run(main: Node) -> void:
	_wolves = main.hunters[0]
	_cats = main.hunters[1]
	_mammoths = main.hunters[2]
	await super(main)


## Open ground without other animals, at an hour of the day.
func _scene(hour: float) -> Vector3:
	var one := _stage(Vector3(40, 0, 0))
	one.node.queue_free()
	game.bears.bears.clear()
	for pack: Hunters in game.hunters:
		for h in pack.animals:
			h.node.queue_free()
		pack.animals.clear()
	_wolves.packs.clear()
	_mammoths.herds.clear()
	game.sky.hours = floorf(game.sky.hours / 24.0) * 24.0 + hour
	var player: Player = game.player
	player.fighting.rest(1.0)
	player.stamina = 100.0
	return player.position


func _pack(at: Vector3, many: int) -> Dictionary:
	for k in many:
		_wolves.add(at + Vector3(cos(k * 2.4), 0, sin(k * 2.4)) * 3.0)
	_wolves._think(0.0)
	return _wolves.packs.values()[0]


## Counts the dens of the whole world.
func homes() -> void:
	for pack: Hunters in game.hunters:
		var found := {}
		var total := 0
		var closest := INF
		var before := Time.get_ticks_msec()
		for x in range(-32, 32):
			for y in range(-16, 16):
				var here := pack.den(Vector2i(x, y))
				if here.is_empty():
					continue
				total += here.count
				var biome: String = Herds.BIOMES[game.world.biome(here.at.x, here.at.z)]
				found[biome] = found.get(biome, 0) + 1
				closest = minf(closest, here.at.distance_to(game._beach))
				if pack._on_first_island(here.at):
					check(false, "%s at %s lives on the first island" % [pack.kind, here.at])
		print("      %s: %d animals, dens %s, the closest %.0f m from the first beach, in %d ms" % [pack.kind, total, found, closest, Time.get_ticks_msec() - before])
		check(total > 0, "%s live somewhere" % pack.kind)
		for biome: String in found:
			check(pack.biomes.has(biome), "%s in %s" % [pack.kind, biome])
	check(_wolves._on_first_island(game._beach), "the first beach is on the first island")


## A pack comes once, however far one of it strays, and wherever it follows somebody.
func streamed() -> void:
	_scene(12.0)
	game.playing = false
	var player: Player = game.player
	var home := {}
	var cell := Vector2i.ZERO
	for x in range(-20, 20):
		for y in range(-14, 14):
			var here := _wolves.den(Vector2i(x, y))
			if home.is_empty() and here.get("count", 0) >= 3:
				home = here
				cell = Vector2i(x, y)
	var of_cell := func() -> int: return _wolves.animals.filter(func(one: Dictionary) -> bool: return one.cell == cell).size()
	var stay := func(at: Vector3) -> void:
		player.position = at
		player.position.y = game.world.height(at.x, at.z)
	_wolves._out.clear()
	stay.call(home.at + Vector3(90, 0, 0))
	_wolves._stream()
	var many: int = of_cell.call()
	check(many >= 2 and many <= home.count, "%d wolves come at a den of %d" % [many, home.count])
	var pack := _wolves.animals.filter(func(one: Dictionary) -> bool: return one.cell == cell)
	pack[0].at = player.position + Vector3(_wolves.hidden + 20.0, 0, 0)
	for k in 3:
		_wolves._stream()
	check(of_cell.call() == many - 1, "one strays and is gone: %d are left" % of_cell.call())
	# The others follow somebody out of their country, and back.
	stay.call(home.at + Vector3(3.2 * Hunters.CELL, 0, 0))
	for one: Dictionary in pack.slice(1):
		one.at = player.position + Vector3(60, 0, 0)
	_wolves._stream()
	stay.call(home.at + Vector3(90, 0, 0))
	for one: Dictionary in pack.slice(1):
		one.at = player.position + Vector3(60, 0, 0)
	_wolves._stream()
	check(of_cell.call() == many - 1, "followed far away and back, they are still %d" % of_cell.call())
	stay.call(home.at + Vector3(3.2 * Hunters.CELL, 0, 0))
	_wolves._stream()
	check(of_cell.call() == 0, "left behind, all are gone")
	stay.call(home.at + Vector3(90, 0, 0))
	_wolves._stream()
	check(of_cell.call() == many, "and the whole pack is there again: %d" % of_cell.call())
	_scene(12.0)
	_wolves._out.clear()
	game.playing = true


## By day a pack looks from afar and goes.
func day() -> void:
	var at := _scene(12.0)
	var pack := _pack(at + Vector3(48, 0, 0), 4)
	check(await _until(func() -> bool: return pack.mood == "watch", 5.0), "by day the pack notices somebody")
	await wait(5.0)
	look_at_point(_wolves.animals[0].node.middle())
	await picture("watch")
	check(await _until(func() -> bool: return pack.mood == "leave", 30.0), "and goes")
	check(game.player.health > 99.0, "without a bite: health %.0f" % game.player.health)


## At night it circles, and bites a back.
func night() -> void:
	var at := _scene(0.0)
	var player: Player = game.player
	var pack := _pack(at + Vector3(44, 0, 0), 4)
	check(await _until(func() -> bool: return pack.mood == "circle", 25.0), "at night the pack circles")
	await wait(5.0)
	var ring := _wolves.animals.map(func(one: Dictionary) -> float: return one.at.distance_to(player.position))
	print("      at %s m" % [ring.map(func(d: float) -> int: return roundi(d))])
	check(ring.min() < 24.0, "close by")
	look_at_point(_wolves.animals[0].node.middle())
	await picture("circle")
	var most := [0]
	var bitten: bool = await _until(func() -> bool:
		most[0] = maxi(most[0], _wolves.animals.filter(func(one: Dictionary) -> bool: return one.mood == "test").size())
		return player.health < 80.0, 60.0)
	check(bitten, "and bites who does nothing: health %.0f" % player.health)
	check(most[0] <= 2, "%d at once at most" % most[0])


## The closest wolf that comes in is faced: the first tests end before a bite.
func facing() -> void:
	var at := _scene(0.0)
	var player: Player = game.player
	var pack := _pack(at + Vector3(30, 0, 0), 4)
	pack.mood = "circle"
	pack.wait = Wolves.PATIENCE
	var past := 0.0
	var tests := 0
	var was := false
	while past < 25.0:
		var coming := _wolves.animals.filter(func(one: Dictionary) -> bool: return one.mood == "test")
		if not coming.is_empty():
			look_at_point(coming[0].node.middle())
		if coming.is_empty() == was:
			was = not was
			tests += int(was)
		await get_tree().process_frame
		past += get_process_delta_time()
	check(tests >= 2, "%d tests in 25 s" % tests)
	check(player.health > 85.0, "who faces them is hardly bitten: health %.0f, boldness %.2f" % [player.health, pack.bold])


func fire() -> void:
	var at := _scene(0.0)
	var pack := _pack(at + Vector3(30, 0, 0), 4)
	var place: Dictionary = game.crafting.put("campfire", _ground(at + Vector3(1.6, 0, 0)), 0.0, {fuel = 5.0})
	check(place.get("fuel", 0.0) > 0.0, "a fire burns")
	pack.mood = "circle"
	pack.wait = Wolves.PATIENCE
	await wait(4.0)
	await picture("fire")
	check(await _until(func() -> bool: return pack.mood == "leave", 40.0), "beside a fire the pack gives up, boldness %.2f" % pack.bold)
	check(game.player.health > 99.0, "without a bite: health %.0f" % game.player.health)


func losses() -> void:
	var at := _scene(0.0)
	var pack := _pack(at + Vector3(20, 0, 0), 4)
	pack.mood = "circle"
	pack.wait = Wolves.PATIENCE
	await wait(1.0)
	var one: Dictionary = _wolves.animals[0]
	one.node.struck(30.0, at)
	check(one.mood == "back" and one.health == 15.0, "a wolf that is struck runs: %s" % one.mood)
	for k in 2:
		_wolves.animals[k].node.struck(60.0, at)
	check(pack.mood == "leave", "a pack that lost two of four goes: %s" % pack.mood)


## A cat comes up behind a back, warns, leaps once and withdraws.
func stalked() -> void:
	var at := _scene(15.0)
	var player: Player = game.player
	player.yaw = 0.0
	var one := _cats.add(at + Vector3(4, 0, 34))
	check(await _until(func() -> bool: return one.mood == "stalk", 5.0), "a cat stalks a back from 34 m")
	check(await _until(func() -> bool: return one.mood == "crouch", 60.0), "it creeps up to %.1f m" % one.at.distance_to(at))
	var from: float = one.at.distance_to(player.position)
	var past := [0.0]
	check(await _until(func() -> bool:
		past[0] += get_process_delta_time()
		return one.mood == "leap", 3.0) and past[0] > 0.6, "warns for %.2f s" % past[0])
	check(await _until(func() -> bool: return player.health < 99.0, 1.5), "and lands its leap from %.1f m: health %.0f, down %s" % [from, player.health, player.fighting._down])
	check(await _until(func() -> bool: return one.mood == "leave", 3.0), "then withdraws")
	var left: float = player.health
	await wait(8.0)
	check(one.at.distance_to(player.position) > 30.0 and player.health >= left - 6.0, "%.0f m away after 8 s, health %.0f" % [one.at.distance_to(player.position), player.health])


## A cat that is looked at lies still, and from close by gives up.
func seen() -> void:
	var at := _scene(15.0)
	var one := _cats.add(at + Vector3(0, 0, 19))
	one.mood = "stalk"
	one.wait = 60.0
	look_at_point(one.node.middle())
	await wait(1.0)
	var was: Vector3 = one.at
	look_at_point(one.node.middle())
	await wait(0.8)
	check(one.at.distance_to(was) < 0.3, "it lies still: moved %.2f m" % one.at.distance_to(was))
	await picture("still")
	check(await _until(func() -> bool:
		look_at_point(one.node.middle())
		return one.mood == "leave", 8.0), "and goes when it was seen: %s" % one.mood)
	check(game.player.health > 99.0, "without a leap")


## The leap is avoided by a roll aside at the right moment.
func dodged() -> void:
	var kept := 0
	for turn in 4:
		var at := _scene(15.0)
		var player: Player = game.player
		player.yaw = 0.0
		var one := _cats.add(at + Vector3(0, 0, 6.5))
		one.mood = "stalk"
		one.wait = 60.0
		await _until(func() -> bool: return one.mood == "leap", 20.0)
		if turn == 0:
			look_at_point(one.node.middle())
		await wait(0.2)
		Input.action_press("right")
		player.fighting.dodge()
		await wait(0.1)
		if turn == 0:
			await picture("leap")
		await wait(0.9)
		Input.action_release("right")
		kept += int(player.health > 99.0)
	check(kept >= 3, "%d of 4 leaps avoided by a roll" % kept)


func dead() -> void:
	for pack: Hunters in game.hunters:
		var at := _scene(12.0)
		var cell := Vector2i(3, 4)
		var one := pack.add(at + Vector3(0, 0, -2.2), cell)
		one.node.struck(5000.0, at)
		check(one.mood == "dead" and game.bears.killed[pack._name(cell)].count == 1, "a dead %s is written down" % pack.kind)
		await wait(2.5)
		var eye: Vector3 = game.player.head()
		var its: Dictionary = game.bears.offer(eye, (one.at + Vector3(0, 0.3, 0) - eye).normalized())
		check(its.has("act"), "it can be skinned: %s" % its.get("text", ""))
		look_at_point(one.at + Vector3(0, 0.3, 0))
		await picture("dead_%s" % pack.kind)
		its.act.call()
		check(game.player.has("hide") and pack.animals.is_empty(), "and gives a hide")
		game.bears.killed.erase(pack._name(cell))


## Mammoths feed and wander, turn to who comes near, and charge who stays.
func herd() -> void:
	var at := _scene(15.0)
	var player: Player = game.player
	for k in 4:
		_mammoths.add(at + Vector3(38 + 7.0 * (k % 2), 0, 9.0 * k - 13.0))
	var one: Dictionary = _mammoths.animals[1]
	check(await _until(func() -> bool: return one.node.act == "feed", 20.0), "mammoths feed")
	await wait(3.0)
	look_at_point(one.at + Vector3(0, 1.8, 0))
	await picture("herd")
	var near: Vector3 = one.at + Vector3(-14, 0, 0)
	stand(_ground(near))
	look_at_point(one.at + Vector3(0, 1.8, 0))
	check(await _until(func() -> bool: return one.mood == "wary", 3.0), "one turns to who is 14 m away")
	await wait(3.0)
	look_at_point(one.at + Vector3(0, 1.8, 0))
	await picture("wary")
	check(player.health > 99.0 and one.mood == "wary", "and does no more: %s" % one.mood)
	stand(_ground(one.at + Vector3(-6, 0, 0)))
	check(await _until(func() -> bool: return one.mood == "charge", 7.0), "who stays at 6 m makes them angry")
	await wait(1.2)
	look_at_point(one.at + Vector3(0, 1.8, 0))
	await picture("trumpet")
	check(await _until(func() -> bool: return player.health < 80.0, 12.0), "and is struck: health %.0f" % player.health)
	player.health = 100.0
	stand(_ground(at + Vector3(-60, 0, 0)))
	check(await _until(func() -> bool: return _mammoths.animals.all(func(m: Dictionary) -> bool: return m.mood == "roam"), 35.0), "far away they calm down")


## What a pack asks of the processor.
func cost() -> void:
	var at := _scene(0.0)
	var pack := _pack(at + Vector3(20, 0, 0), 5)
	pack.mood = "circle"
	pack.wait = Wolves.PATIENCE
	await wait(1.0)
	var spent := 0
	for k in 120:
		var before := Time.get_ticks_usec()
		_wolves.follow(0.0001)
		spent += Time.get_ticks_usec() - before
		await get_tree().process_frame
	print("      five wolves that circle: %.2f ms a frame" % (spent / 120000.0))
