## Puts bears before food, people, fire and spears, and looks at what they do.
##
## Run with `-- --new --script=res://checks/bears.gd`; `--pictures=FOLDER` shows them, `--parts=home,store`
## plays a part.
extends "res://checks/play.gd"

## Harm of the blows that landed, and where from.
var _blows: Array = []


func _init() -> void:
	called = "bears"
	parts = ["home", "store", "house", "guard", "carry", "fear", "hunt", "cornered", "surprised", "saved"]


## Sets the stage: noon, no wind, only one bear, `off` from the castaway on open ground.
func _stage(off: Vector3) -> Dictionary:
	var bears: Bears = game.bears
	for one in bears.bears:
		one.node.queue_free()
	bears.bears.clear()
	for place: Dictionary in game.crafting.places:
		place.node.queue_free()
	game.crafting.places.clear()
	bears._kitchens.clear()
	game.player.bag.clear()
	game.player.health = 100.0
	game.player.food = 80.0
	for d in game.herds.deer:
		d.node.queue_free()
	game.herds.deer.clear()
	game.sky.speed = 0.0
	game.sky.hours = floorf(game.sky.hours / 24.0) * 24.0 + 12.0
	var middle := _open()
	stand(middle)
	var one := bears.add(middle + off)
	one.hunger = 0.9
	one.wait = 1.0
	return one


## A place near the first beach with ground that a bear walks on for 30 m about it, and few trees.
func _open() -> Vector3:
	var best := Vector3.INF
	var score := INF
	for k in 8000:
		var p: Vector3 = _ground(game.crafting.home + Vector3(cos(k * 2.4), 0, sin(k * 2.4)) * sqrt(k) * 12.0)
		if p.y < 2.2 or game.world.normal(p.x, p.z).y < 0.98 or not game.herds._walkable(p.x, p.z):
			continue
		var bad := 0.0
		for j in 48:
			var q := p + Vector3(cos(j * TAU / 16), 0, sin(j * TAU / 16)) * (10.0 + 10.0 * (j / 16))
			bad += 5.0 * float(not game.herds._walkable(q.x, q.z)) + 0.05 * absf(game.world.height(q.x, q.z) - p.y)
		if bad < score:
			bad += 3.0 * game.world.trees_near(p.x, p.z, 8.0).size() + 0.5 * game.world.trees_near(p.x, p.z, 27.0).size()
		if bad < score:
			score = bad
			best = p
	return best


func _ground(at: Vector3) -> Vector3:
	return Vector3(at.x, game.world.height(at.x, at.z), at.z)


func _basket(at: Vector3, yaw: float, more: Dictionary) -> Dictionary:
	return game.crafting.put("basket", _ground(at), yaw, more)


## Lets the game run until something is so, or the time is up; gives whether it came.
func _until(what: Callable, seconds: float) -> bool:
	var past := 0.0
	while past < seconds:
		if what.call():
			return true
		await get_tree().process_frame
		past += get_process_delta_time()
	return what.call()


func home() -> void:
	var bears: Bears = game.bears
	var beach: Vector3 = game._beach
	bears.populate()
	check(bears.bears.size() == Bears.COUNT, "%d bears live on the first island" % bears.bears.size())
	for one in bears.bears:
		var away: float = Vector2(one.at.x - beach.x, one.at.z - beach.z).length()
		check(away >= Bears.NEAR - 1.0 and away <= Bears.FAR + 1.0 and game.world.height(one.at.x, one.at.z) > 1.0, "a home %.0f m from the first beach, at %s" % [away, one.at])
	check(bears.bears[0].at.distance_to(bears.bears[1].at) > 60.0, "far from each other: %.0f m" % bears.bears[0].at.distance_to(bears.bears[1].at))
	check(bears.home(0) == bears.home(0), "a bear always has the same home")


func store() -> void:
	var one := _stage(Vector3(24, 0, 0))
	var middle: Vector3 = game.player.position
	var basket: Dictionary = _basket(middle + Vector3(6, 0, 0), 0.0, {store = {"trout": 5, "stick": 3}})
	stand(middle + Vector3(-28, 0, 0))
	check(await _until(func() -> bool: return one.mood == "come", 6.0), "fish in a basket draws a bear from 18 m")
	check(await _until(func() -> bool: return one.mood == "eat", 90.0), "it comes up to the basket and eats, now %s at %.1f m" % [one.mood, one.at.distance_to(basket.node.global_position)])
	stand(middle + Vector3(-6, 0, 3))
	look_at_point(one.at + Vector3(0, 0.5, 0))
	await picture("eat")
	stand(middle + Vector3(-28, 0, 0))
	check(await _until(func() -> bool: return not basket.store.has("trout"), 40.0), "the fish are gone, the sticks stay: %s" % basket.store)
	check(basket.store.get("stick", 0) == 3, "and it leaves what is no food")


## A room of 4 m with a door on its far side in Z.
func _room(at: Vector3) -> Dictionary:
	var pieces := []
	for x in 2:
		for z in 2:
			pieces.append(["floor", x, 0, z, 0, 0])
	for k in 2:
		pieces.append_array([["wall", k, 0, 0, 0, 0], ["wall", 0, 0, k, 1, 0], ["wall", 2, 0, k, 1, 0], ["doorway" if k == 0 else "wall", k, 0, 2, 0, 0]])
	game.crafting.building.restore([{at = [at.x, at.y + 0.15, at.z], yaw = 0.0, pieces = pieces}])
	return game.crafting.building.houses[-1]


func _tear_down(room: Dictionary) -> void:
	for piece: Dictionary in room.pieces.values():
		piece.node.queue_free()
	game.crafting.building.houses.erase(room)
	game.crafting.building._near_at = Vector3.INF


## A store in a house of one room: safe behind a shut door, not behind an open one.
func house() -> void:
	var one := _stage(Vector3(24, 0, 0))
	var bears: Bears = game.bears
	var building: Building = game.crafting.building
	var goal: Vector3 = game.player.position
	check(not bears.way_in(one.at, goal).is_empty(), "nothing in the way in the open")
	var room := _room(goal)
	var inside: Vector3 = room.pieces.values().filter(func(p: Dictionary) -> bool: return p.kind == "floor").reduce(func(sum: Vector3, p: Dictionary) -> Vector3: return sum + p.at.origin * 0.25, Vector3.ZERO)
	stand(goal + Vector3(-30, 0, 0))
	check(building.near(inside).size() == 12, "a room of %d pieces stands about the store" % building.near(inside).size())
	var before := Time.get_ticks_usec()
	var way := bears.way_in(one.at, inside)
	print("      looked for a way in for %.1f ms" % ((Time.get_ticks_usec() - before) / 1000.0))
	check(way.is_empty(), "no way in through walls and a shut door")
	var basket: Dictionary = game.crafting.put("basket", inside + Vector3(0.3, 0, -0.3), 0.0, {store = {"trout": 4}})
	check(not await _until(func() -> bool: return one.mood == "eat", 35.0) and basket.store.get("trout", 0) == 4, "the bear cannot get at it")
	building.turn_door(room.pieces.values().filter(func(p: Dictionary) -> bool: return p.kind == "doorway")[0])
	check(not bears.way_in(one.at, inside).is_empty(), "an open door is a way in")
	basket.erase("shut_for")
	one.mood = "roam"
	one.spared = 0.0
	check(await _until(func() -> bool: return one.mood == "eat", 75.0), "and the bear takes it, now %s at %.1f m" % [one.mood, one.at.distance_to(inside)])
	_tear_down(room)


## Somebody who takes the food of a bear is warned first, and struck if they stay.
func guard() -> void:
	var one := _stage(Vector3(12, 0, 0))
	var middle: Vector3 = game.player.position
	var basket: Dictionary = _basket(middle + Vector3(6, 0, 0), 0.0, {store = {"trout": 30}})
	stand(middle + Vector3(-28, 0, 0))
	check(await _until(func() -> bool: return one.mood == "eat", 50.0), "it eats")
	one.known = 0.5
	stand(one.at + (middle - one.at).normalized() * 5.5)
	look_at_point(one.at + Vector3(0, 0.6, 0))
	var seen := []
	var health: float = game.player.health
	var last := [""]
	check(await _until(func() -> bool:
		if one.mood != last[0]:
			last[0] = one.mood
			seen.append(one.mood)
		return one.mood == "bluff", 6.0), "it warns whoever comes close: %s" % [seen])
	await _until(func() -> bool: return one.node.act == "pound", 5.0)
	await wait(0.25)
	await picture("bluff")
	check(game.player.health >= health - 0.5 and one.at.distance_to(game.player.position) > 1.8, "and stops %.1f m short, without a blow" % one.at.distance_to(game.player.position))
	stand(one.at + (middle - one.at).normalized() * 1.8)
	check(await _until(func() -> bool: return one.mood == "attack", 8.0), "it strikes who stays: %s" % one.mood)
	await _until(func() -> bool: return one.node.act == "swipe", 5.0)
	await wait(0.3)
	await picture("swipe")
	check(await _until(func() -> bool: return one.mood == "flee", 14.0), "and leaves after its blows: %s" % one.mood)


## With raw meat in the bag one is followed, never hunted.
func carry() -> void:
	var one := _stage(Vector3(26, 0, 0))
	var player: Player = game.player
	player.gain("venison", 8)
	look_at_point(one.at)
	check(await _until(func() -> bool: return one.mood == "come", 6.0), "raw meat in the bag draws a bear")
	var moods := {}
	var nearest := [INF]
	await _until(func() -> bool:
		moods[one.mood] = true
		nearest[0] = minf(nearest[0], one.at.distance_to(player.position))
		return moods.has("back"), 58.0)
	print("      %s, never closer than %.1f m" % [moods.keys(), nearest[0]])
	check(not moods.has("attack"), "it does not attack who only carries meat")
	check(moods.has("back") or moods.has("roam"), "and gives up in the end")
	player.bag.clear()


func fear() -> void:
	var one := _stage(Vector3(14, 0, 0))
	var middle: Vector3 = game.player.position
	game.bears.noise(one.at + Vector3(-15, 0, 0), 110.0)
	check(one.mood == "flee", "the crash of a tree drives it off")
	var from: float = one.at.distance_to(middle)
	await wait(4.0)
	check(one.at.distance_to(middle) > from + 12.0, "it is %.0f m further after 4 s" % (one.at.distance_to(middle) - from))
	one = _stage(Vector3(16, 0, 0))
	middle = game.player.position
	var fire: Dictionary = game.crafting.put("campfire", _ground(middle + Vector3(3, 0, 0)), 0.0)
	var basket: Dictionary = _basket(middle + Vector3(4.5, 0, 0), 0.0, {store = {"trout": 6}})
	stand(middle + Vector3(-30, 0, 0))
	var nearest := [INF]
	await _until(func() -> bool:
		nearest[0] = minf(nearest[0], one.at.distance_to(fire.node.global_position))
		return false, 25.0)
	check(basket.store.get("trout", 0) == 6, "food beside a fire is safe: the bear came within %.1f m" % nearest[0])


func hunt() -> void:
	var one := _stage(Vector3(9, 0, 0))
	var player: Player = game.player
	var throws := 0
	one.node.perform("eat")
	while one.mood != "dead" and throws < 5:
		one.mood = "roam"
		one.known = 1.0
		one.spared = 60.0
		stand(one.at + Vector3(-7, 0, 0))
		player.gain("spear")
		player.take_tool(2)
		player._swing = 0.0
		look_at_point(one.node.middle())
		player.swing()
		throws += 1
		await wait(0.9)
	check(one.mood == "dead" and throws > 1, "%d spears bring down a bear" % throws)
	await wait(2.0)
	stand(one.at + Vector3(-2.6, 0, 1.0))
	look_at_point(one.at + Vector3(0, 0.3, 0))
	await picture("down")
	# Spears that lie beside it may come first.
	for tries in 6:
		look_at_point(one.at + Vector3(0, 0.3, 0))
		var offer := player.offer()
		print("      ", offer.get("text", "nothing"))
		if offer.has("act"):
			offer.act.call()
		await wait(0.1)
		if player.has("bear_hide"):
			break
	check(player.has("venison", Bear.ALL.black_bear.meat) and player.has("bear_hide", 2) and player.has("fat", 3), "meat, hides and fat: %s" % player.bag)


## Frightened, a bear runs; with its back to the walls of a room it fights.
func cornered() -> void:
	var one := _stage(Vector3(7, 0, 0))
	game.bears.noise(game.player.position, 60.0)
	check(one.mood == "flee", "in the open a bear 7 m away runs from a noise")
	var goal: Vector3 = game.player.position
	var room := _room(goal)
	var door: Dictionary = room.pieces.values().filter(func(p: Dictionary) -> bool: return p.kind == "doorway")[0]
	game.crafting.building.turn_door(door)
	var out: Vector3 = ((door.at.origin - (goal + Vector3(1, 0, 1))) * Vector3(1, 0, 1)).normalized()
	one = _stage(Vector3.ZERO)
	one.at = goal + Vector3(1, 0, 1) - out * 0.6
	one.spared = 60.0
	stand(door.at.origin + out * 2.5)
	check(game.bears.cornered(one, game.player.position), "a room with somebody in the door is a corner")
	game.bears.noise(game.player.position, 60.0)
	check(one.mood == "attack", "there it attacks: %s" % one.mood)
	_tear_down(room)


## Somebody who is suddenly close is attacked; one seen from afar is not.
func surprised() -> void:
	var one := _stage(Vector3(3.6, 0, 0))
	one.hunger = 0.0
	one.spared = 60.0
	one.known = 0.0
	check(await _until(func() -> bool: return one.mood == "attack", 5.0), "it attacks whoever is suddenly 3.6 m away: %s" % one.mood)
	one = _stage(Vector3(18, 0, 0))
	one.hunger = 0.0
	one.spared = 60.0
	var moods := {}
	await _until(func() -> bool:
		moods[one.mood] = true
		return false, 12.0)
	check(not moods.has("attack") and not moods.has("bluff"), "but not whoever is 18 m away: %s" % [moods.keys()])


## A killed bear stays away for its days, in a game read back too.
func saved() -> void:
	var bears: Bears = game.bears
	_stage(Vector3(30, 0, 0))
	for one in bears.bears:
		one.node.queue_free()
	bears.bears.clear()
	bears.populate()
	check(bears.bears.size() == Bears.COUNT, "%d bears" % bears.bears.size())
	bears.bears[1].node.struck(500.0, game.player.position)
	check(bears.killed.has("1"), "a kill is noted")
	var copy := "user://bears-%d.json" % OS.get_process_id()
	check(Saving.write(game, copy), "saved")
	bears.killed = {}
	for one in bears.bears:
		one.node.queue_free()
	bears.bears.clear()
	check(Saving.read(game, copy), "read back")
	DirAccess.remove_absolute(copy)
	bears.populate()
	check(bears.bears.size() == 1 and bears.bears[0].which == 0, "only the other one lives")
	game.sky.hours += Bears.REGROW * 24.0 + 1.0
	bears.populate()
	check(bears.bears.size() == Bears.COUNT, "another comes %d days later" % Bears.REGROW)
