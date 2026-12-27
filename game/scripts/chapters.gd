## Later parts of the game, for the test mode (`Trial`): each sets up a game that has just begun as if
## one had played that far, with what `Graph` says one can have by then.
class_name Chapters

## `about` is shown in the test menu. Those with a `land` begin aboard, off that island of `Graph.LANDS`.
const ALL := {
	"waking": {name = "Waking on the beach", about = "The first minutes of a new game."},
	"settled": {name = "First island, settled", about = "A house, a fire, tools, a leather coat, and a sailing boat at anchor."},
	"cave": {name = "Before the cave", about = "At the mouth, by day, with a torch, a spear and bandages."},
	"bear": {name = "The great bear", about = "In its hall. It sleeps until you come close."},
	"table": {name = "The stone table", about = "The great bear is dead, and the chamber behind it open."},
	"north": {name = "The boreal island", about = "Aboard, just off the shore.", land = true},
	"dry": {name = "The dry island", about = "Aboard, just off the shore.", land = true},
	"tropics": {name = "The tropical island", about = "Aboard, just off the shore.", land = true},
	"south": {name = "The southern island", about = "Aboard, just off the shore.", land = true},
	"ice": {name = "The island in the ice", about = "Aboard, just off the shore.", land = true},
}
## A hut of one room, for `Building.raise`.
const HUT := [["floor", 0, 0, 0, 0], ["floor", 0, 0, 1, 0], ["wall", 0, 0, 0, 0], ["wall", 0, 0, 0, 1], ["wattle", 0, 0, 1, 1], ["wall", 1, 0, 0, 1],
	["window", 1, 0, 1, 1], ["doorway", 0, 0, 2, 0], ["roof", 0, 2, 1, 0], ["roof", 0, 2, 0, 2],
	["gable", 0, 2, 0, 1], ["gable", 0, 2, 1, 3], ["gable", 1, 2, 0, 1], ["gable", 1, 2, 1, 3]]
## What makes another thing useless to carry.
const BETTER := {"axe": "bronze_axe", "spear": "bronze_spear", "coat": "bear_coat", "torch": "lamp"}
## How many of what is used up; of everything else, one. Chosen by eye.
const SPARE := {heal = 3, drink = 2}
## Meters from the bear at which its chapter begins: it wakes at `GreatBear.WAKES`.
const OFF := 10.5


## Sets up a chapter, before anything about the player is loaded.
static func begin(game: Node, key: String) -> void:
	if key == "waking":
		return
	var player: Player = game.player
	var cave: Cave = game.landscape.cave
	player.food = 90.0
	var land := _land_of(key)
	game.thoughts.said.assign(Thoughts.WAKING + (["light", "hill", "cave", "leaving"] if land > 0 or key == "table" else ["light", "hill"]))
	var lands := Graph.LANDS.slice(0, maxi(land, 1)).map(func(l: Dictionary) -> String: return l.key)
	# Nobody has the claw of the great bear before it is dead.
	var have := Graph.reach(lands, true, "" if land > 0 or key == "table" else "great_claw")
	for thing: String in Graph.THINGS:
		if have.has(thing):
			player.known[thing] = true
	var bag := kit(have, maxi(land, 1))
	for thing: String in bag:
		player.gain(thing, bag[thing])
	if land > 0:
		_past(game, lands)
		_arrive(game, land, have)
		return
	if key == "settled" or not cave.there:
		_settle(game)
		return
	game.sky.hours = fair(game.sky, cave.places.mouth, 10.0, 3.0)
	var inward: Vector3 = cave.places.inward
	player.yaw = atan2(-inward.x, -inward.z)
	if key == "cave":
		var at: Vector3 = cave.places.mouth - inward * 9.0
		at.y = game.world.height(at.x, at.z)
		player.position = at
		return
	var on: Vector3 = cave.places.hall - inward * OFF
	if key == "table":
		cave.restore({opened = true, guard = {dead = true}})
		on = cave.places.door - inward * 4.0
	player.position = Vector3(on.x, cave.rock.floor(on + Vector3(0, 0.3, 0)), on.z)


## Place of an island among `Graph.LANDS`, or -1.
static func _land_of(key: String) -> int:
	return Graph.LANDS.find_custom(func(l: Dictionary) -> bool: return l.key == key) if ALL[key].has("land") else -1


## What one carries who can have all of `have` and is about to live on the island number `land`.
static func kit(have: Dictionary, land: int) -> Dictionary:
	var later := {}
	for l: Dictionary in Graph.LANDS.slice(land + 1):
		for key: String in l.needs:
			later[key] = true
	var out := {}
	var meals: Array[String] = []
	for key: String in Graph.THINGS:
		var thing: Dictionary = Graph.THINGS[key]
		# What only a later island asks for is not made yet.
		if not have.has(key) or later.has(key) and key not in Graph.LANDS[land].needs:
			continue
		if thing.has("use") and thing.use != "moor":
			out[key] = SPARE.get(thing.use, 1)
		elif thing.has("food"):
			meals.append(key)
	for worse: String in BETTER:
		if out.has(BETTER[worse]):
			out.erase(worse)
	meals.sort_custom(func(a: String, b: String) -> bool: return Graph.THINGS[a].food > Graph.THINGS[b].food)
	for key in meals.slice(0, 2):
		out[key] = 3
	for key: String in Graph.LANDS[land].needs:
		if Graph.THINGS.has(key) and not out.has(key):
			out[key] = 2
	# What mends and feeds the station of the island, but for what lies about everywhere.
	for station: Dictionary in Graph.STATIONS.values():
		if station.land != Graph.LANDS[land].key:
			continue
		for needs: Dictionary in [station.mended, station.fuel]:
			for key: String in needs:
				if have.has(key) and Graph.FOUND.get(key, {}).get("from", "") != "ground":
					out[key] = maxi(out.get(key, 0), needs[key])
	return out


## The first hour of that time of day, from the second day on, with fair weather at a place for six
## hours, and with a wind of about `wind` m/s.
static func fair(sky: Sky3D, at: Vector3, hour: float, wind: float) -> float:
	var best := hour + 24.0
	var score := INF
	for day in range(1, 60):
		var worth := 0.0
		for later: float in [0.0, 2.0, 4.0, 6.0]:
			var w := sky.weather.at(at.x, at.z, day * 24.0 + hour + later)
			worth = maxf(worth, absf(w.cover - 0.3) * 6.0 + w.rain * 4.0 + w.fog * 10.0 + absf(w.wind.length() - wind) * 0.5)
		if worth < score:
			score = worth
			best = day * 24.0 + hour
	return best


## The islands before are done with: the cave is open, and their stations work.
static func _past(game: Node, lands: Array) -> void:
	var cave: Cave = game.landscape.cave
	if cave.there:
		var next := cave.leads_to()
		cave.restore({opened = true, clue = [next.x, next.y, next.z], guard = {dead = true, taken = true}})
	var stations := {}
	for kind: String in Graph.STATIONS:
		if Graph.STATIONS[kind].land in lands:
			stations[kind] = {whole = true, known = true}
	game.stations.restore(stations)


static func _arrive(game: Node, land: int, have: Dictionary) -> void:
	var place: Dictionary = Graph.LANDS[land]
	var shore := Vector3(place.about.x, 0, place.about.y)
	for site: Dictionary in game.world.sites():
		if site.id == place.site:
			shore = site.place
	var at := off_shore(game, shore, 6.0)
	game.sky.hours = fair(game.sky, at, 9.0, 6.0)
	var boat := _boat(game, at, shore, have)
	game.player.position = at
	game.player.board(boat)


static func _boat(game: Node, at: Vector3, bow_to: Vector3, have: Dictionary) -> Boat:
	var way := bow_to - at
	var boat: Boat = game.crafting.launch("karve", 1, Vector3(at.x, 0.3, at.z), atan2(-way.x, -way.z))
	boat.stone = true
	for r: Dictionary in Graph.RECIPES:
		if r.has("boats") and "karve" in r.boats and have.has(r.key):
			Fitting.fit(boat, r.key)
	return boat


## The closest water to a place that is at least so deep, open for `wide` meters to most sides, free of ice,
## and before a shore on which one can walk up.
static func off_shore(game: Node, from: Vector3, deep: float, wide := 300.0) -> Vector3:
	var land: Landscape = game.landscape
	for k in 60000:
		var at := from + Vector3(cos(k * 2.4), 0, sin(k * 2.4)) * sqrt(k) * 20.0
		if absf(at.z) > EmbrumeWorld.size().y * 0.5 - 400.0 or land.depth(at.x, at.z) < deep:
			continue
		var free := 0
		var clear := land.ice.top(at) == -INF
		for j in 8:
			var way := Vector3(cos(j * TAU / 8), 0, sin(j * TAU / 8))
			var near := at + way * 25.0
			var far := at + way * wide
			clear = clear and land.depth(near.x, near.z) > deep * 0.5 and land.ice.top(near) == -INF
			free += int(land.depth(far.x, far.z) > deep)
		# The open sea, not a pond or the head of a narrow bay.
		if clear and free >= 4 and _lands(land, at, from):
			return Crossing.true_place(Vector3(at.x, 0.3, at.z))
	return Vector3(from.x, 0.3, from.z)


## Whether the first land from the water towards a place rises gently.
static func _lands(land: Landscape, at: Vector3, to: Vector3) -> bool:
	var way := ((to - at) * Vector3(1, 0, 1)).normalized()
	for k in range(1, 200):
		var shore := at + way * k * 5.0
		if land.depth(shore.x, shore.z) < 0.0:
			return range(1, 7).all(func(j: int) -> bool:
				var p := shore + way * j * 5.0
				return -land.depth(p.x, p.z) < 1.5 + j * 2.0)
	return false


## Level, open ground without a trunk within `room` meters, the best among `tries` places about `from`.
static func clearing(world: EmbrumeWorld, from: Vector3, room: float, tries := 30000) -> Vector3:
	var best := Vector3.INF
	var score := INF
	for k in tries:
		var p := from + Vector3(cos(k * 2.4), 0, sin(k * 2.4)) * sqrt(k) * 8.0
		p.y = world.height(p.x, p.z)
		if p.y < 2.2 or p.y > 80.0 or world.normal(p.x, p.z).y < 0.98 or world.ground(p.x, p.z).w > 8.0:
			continue
		var steep := 0.0
		for j in 8:
			steep = maxf(steep, absf(world.height(p.x + cos(j * TAU / 8) * room, p.z + sin(j * TAU / 8) * room) - p.y))
		var worth := steep + world.trees_near(p.x, p.z, room).size() * 3.0
		if worth < score:
			score = worth
			best = p
	return best


## On the first beach: a hut with a bed and a chest, a fire and a workbench before it, a boat at anchor.
static func _settle(game: Node) -> void:
	var player: Player = game.player
	var crafting: Crafting = game.crafting
	var bay := off_shore(game, crafting.beach, 2.0, 60.0)
	var way := ((bay - crafting.beach) * Vector3(1, 0, 1)).normalized()
	game.sky.hours = fair(game.sky, crafting.beach, 9.0, 5.0)
	# The hut is 2 m wide and 4 m long, from z = -1 to 3; its door, at the far end, looks to the sea.
	var frame := Transform3D(Basis(Vector3.UP, atan2(way.x, way.z)), crafting.beach - way * 7.0)
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 3), Vector2(-1, 3)]:
		var p := frame * Vector3(corner.x, 0, corner.y)
		frame.origin.y = maxf(frame.origin.y, game.world.height(p.x, p.z) + 0.1)
	crafting.building.raise(HUT, frame)
	var yaw := frame.basis.get_euler().y
	var ground := func(x: float, z: float) -> Vector3:
		var p := frame * Vector3(x, 0, z)
		p.y = game.world.height(p.x, p.z)
		return p
	var bed := frame * Vector3(-0.4, 0, 0.15)
	crafting.put("bed", bed, yaw)
	crafting.home = bed + frame.basis.x * 0.9
	crafting.put("chest", frame * Vector3(0.6, 0, 2.0), yaw - PI / 2, {store = {"stick": 20, "stone": 20, "rope": 6, "cloth": 4, "leather": 2}})
	crafting.put("spit", ground.call(-1.5, 6.5), yaw)
	crafting.put("workbench", ground.call(3.0, 3.0), yaw - PI / 2)
	var boat := _boat(game, bay, crafting.beach, {})
	boat.drop(Vector3(bay.x, game.world.height(bay.x, bay.z), bay.z))
	player.position = ground.call(2.0, 10.0)
	var to := frame * Vector3(0, 0, 3.0) - player.position
	player.yaw = atan2(-to.x, -to.z)
