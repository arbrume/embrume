## Proves the graph of `Graph`: everything can be reached, nothing needs itself, every island and every
## thing is needed. Then looks in the world itself for each raw thing on its island.
##
## Run with `-- --new --script=res://checks/graph.gd`; `--parts=whole` alone needs no time.
extends "res://checks/play.gd"

## What a thing can do by itself, each of which the game knows.
const USES: Array[String] = ["strike", "light", "fish", "heal", "warm", "cool", "moor", "dig", "drink", "cook", "grip"]


func _init() -> void:
	called = "graph"
	parts = ["whole", "chain", "uses", "world"]


## All that can be had on some of the islands, by asking again until nothing new comes. Without
## `gates` one gets everywhere at once. `never` is left out: what needs it is out of reach too.
func reach(lands: Array, gates := true, never := "") -> Dictionary:
	var have := {}
	var there := {}
	var before := -1
	while before != have.size() + there.size():
		before = have.size() + there.size()
		for land in Graph.LANDS:
			if land.key in lands and (not gates or land.needs.all(func(k: String) -> bool: return have.has(k))):
				there[land.key] = true
		for key: String in Graph.FOUND:
			var rule: Dictionary = Graph.FOUND[key]
			if key != never and there.has(rule.land) and (not rule.has("tool") or have.has(rule.tool)):
				have[key] = true
		for kind: String in Furniture.ALL:
			if _met(Furniture.ALL[kind], have):
				have[kind] = true
		for kind: String in Graph.STATIONS:
			var s: Dictionary = Graph.STATIONS[kind]
			if there.has(s.land) and _all(s.mended, have) and _all(s.fuel, have):
				have[kind] = true
		for r: Dictionary in Graph.RECIPES:
			if r.key != never and _met(r, have):
				have[r.key] = true
	for key: String in there:
		have["land " + key] = true
	return have


static func _all(needs: Dictionary, have: Dictionary) -> bool:
	return needs.keys().all(func(k: String) -> bool: return have.has(k))


func _met(r: Dictionary, have: Dictionary) -> bool:
	if not _all(r.needs, have) or r.has("timber") and not have.has("timber") or r.has("fire") and not have.has("campfire"):
		return false
	if r.has("by") and not have.has(r.by) or r.has("tool") and not have.has(r.tool):
		return false
	if r.has("any") and not Graph.THINGS.keys().any(func(k: String) -> bool: return Graph.THINGS[k].get("sort", "") == r.any and have.has(k)):
		return false
	return not r.has("boats") or r.boats.any(func(k: String) -> bool: return have.has(k))


## Every name in the graph is that of something, with a picture and words.
func whole() -> void:
	var made := {}
	for r: Dictionary in Graph.RECIPES:
		made[r.key] = true
	var wrong: Array[String] = []
	var names := func(where: String, needs: Dictionary) -> void:
		for key: String in needs:
			if not Graph.THINGS.has(key):
				wrong.append("%s: %s" % [where, key])
	for r: Dictionary in Graph.RECIPES:
		names.call(r.key, r.needs)
		if r.has("by") and not Furniture.ALL.has(r.by) and not Graph.STATIONS.has(r.by) or r.has("hours") != Graph.STATIONS.has(r.get("by", "")):
			wrong.append("%s: made by %s" % [r.key, r.get("by", "")])
		if r.has("after") and not Graph.THINGS.has(r.after):
			wrong.append("%s: after %s" % [r.key, r.after])
		if not Graph.THINGS.has(r.key) and not r.has("place") and not r.has("boats"):
			wrong.append("%s: made, but no thing" % r.key)
	for kind: String in Graph.STATIONS:
		names.call(kind, Graph.STATIONS[kind].mended)
		names.call(kind, Graph.STATIONS[kind].fuel)
	for key: String in Graph.THINGS:
		if not made.has(key) and not Graph.FOUND.has(key):
			wrong.append("%s: neither found nor made" % key)
	var bare := (Graph.THINGS.keys() + made.keys() + Graph.STATIONS.keys()).filter(func(k: String) -> bool: return not ResourceLoader.exists("res://icons/%s.png" % k) and not Furniture.ALL.has(k))
	check(wrong.is_empty(), "every name in the graph is known %s" % [wrong])
	check(bare.is_empty(), "everything has an icon %s" % [bare])
	print("      %d things, %d recipes, %d stations, %d islands" % [Graph.THINGS.size(), Graph.RECIPES.size(), Graph.STATIONS.size(), Graph.LANDS.size()])


## One gets from the first beach to the last island, and none of them can be left out.
func chain() -> void:
	var lands := Graph.LANDS.map(func(l: Dictionary) -> String: return l.key)
	var have := reach(lands)
	var goals: Array = Graph.THINGS.keys() + Graph.STATIONS.keys() + Graph.RECIPES.map(func(r: Dictionary) -> String: return r.key) + lands.map(func(l: String) -> String: return "land " + l)
	var lost := goals.filter(func(k: String) -> bool: return not have.has(k))
	check(lost.is_empty(), "everything can be reached %s" % [lost])
	var itself := goals.filter(func(k: String) -> bool: return Graph.RECIPES.any(func(r: Dictionary) -> bool: return r.key == k and r.needs.has(k)))
	check(itself.is_empty(), "nothing is made of itself %s" % [itself])
	for k in Graph.LANDS.size():
		var land: Dictionary = Graph.LANDS[k]
		var without := reach(lands.filter(func(l: String) -> bool: return l != land.key))
		var gone := goals.filter(func(g: String) -> bool: return not without.has(g))
		if k + 1 < Graph.LANDS.size():
			var next: String = Graph.LANDS[k + 1].key
			check(not without.has("land " + next), "without the island \"%s\" one never lives on \"%s\"" % [land.key, next])
			var so_far := reach(lands.slice(0, k + 1))
			check(Graph.LANDS[k + 1].needs.all(func(n: String) -> bool: return so_far.has(n)), "and what \"%s\" asks for comes from before it: %s" % [next, Graph.LANDS[k + 1].needs])
		else:
			check(gone.size() > 1, "without the island \"%s\" one never has: %s" % [land.key, gone])


## Everything is good for something: eaten, used by itself, or needed for something else.
func uses() -> void:
	var used := {"timber": true}
	var take := func(needs: Dictionary) -> void:
		for key: String in needs:
			used[key] = true
	for list: Array in [Graph.RECIPES, Furniture.ALL.values(), Pieces.ALL.values()]:
		for r: Dictionary in list:
			take.call(r.get("needs", {}))
			if r.has("any"):
				for key: String in Graph.THINGS:
					if Graph.THINGS[key].get("sort", "") == r.any:
						used[key] = true
			if r.has("tool"):
				used[r.tool] = true
	for s: Dictionary in Graph.STATIONS.values():
		take.call(s.mended)
		take.call(s.fuel)
	var idle := Graph.THINGS.keys().filter(func(k: String) -> bool: return not used.has(k) and not Graph.THINGS[k].has("food") and not Graph.THINGS[k].has("use"))
	check(idle.is_empty(), "every thing is good for something %s" % [idle])
	var odd := Graph.THINGS.keys().filter(func(k: String) -> bool: return Graph.THINGS[k].has("use") and not Graph.THINGS[k].use in USES)
	check(odd.is_empty(), "and every use is one the game knows %s" % [odd])
	var stations := Graph.STATIONS.keys().filter(func(k: String) -> bool: return not Graph.RECIPES.any(func(r: Dictionary) -> bool: return r.get("by", "") == k))
	check(stations.is_empty(), "every station makes something %s" % [stations])


## Counts each raw thing within a walk of its station, or of the first beach, in this very world.
func world() -> void:
	for kind: String in Seams.kinds():
		var land: String = Graph.FOUND[kind].land
		var middle: Vector3 = game._beach
		for station: String in Graph.STATIONS:
			if Graph.STATIONS[station].land == land:
				middle = game.stations.all[station].at
		var count := 0
		var near := INF
		var reach_out := int(1500.0 / Gathering.CELL)
		var center := Vector2i((Vector2(middle.x, middle.z) / Gathering.CELL).round())
		# One cell in eight is enough to tell how many there are.
		for j in range(-reach_out, reach_out, 2):
			for i in range(-reach_out + posmod(j, 4), reach_out, 4):
				var found: Dictionary = game.gathering._content(center + Vector2i(i, j))
				if found.get("kind", "") == kind:
					count += 1
					near = minf(near, Crossing.nearest(found.at, middle).distance_to(middle))
		check(count >= 5, "%s on the island \"%s\": about %d places within 1.5 km, one after %.0f m" % [Items.ALL[kind].name, land, count * 8, near])
