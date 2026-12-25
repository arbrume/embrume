## The old stations of the islands: found, not built, one in each climate. One mends them, lays in the
## fuel, loads them, comes back when the hours have passed, and takes out what they made.
class_name Stations
extends Node3D

signal said(text: String)

## From so far a station is built, and one that was seen from so close is on the map.
const NEAR := 900.0
const KNOWN := 70.0
## Meters from the middle of a site, which is level for 20 m around, to the station beside it.
const ASIDE := 14.0

var landscape: Landscape
var sky: Sky3D
## By kind: `at`, `yaw`, whether it is `whole`, `fuelled` and `known`, its `load` ({key, count}, empty
## for none), the hour when that is `done`, and its `node` while one is close.
var all := {}

var _wait := 0.0
## The station whose shapes a thread makes, the thread's task, and the shapes.
var _making := ""
var _task := -1
var _shapes := {}


func setup(land: Landscape, air: Sky3D, sites: Array) -> void:
	landscape = land
	sky = air
	for kind: String in Graph.STATIONS:
		var spot := _spot(kind, sites)
		all[kind] = {at = spot.at, yaw = spot.yaw, whole = false, fuelled = false, known = false, load = {}, done = 0.0, node = null}


static func land_of(kind: String) -> Dictionary:
	return Graph.LANDS.filter(func(l: Dictionary) -> bool: return l.key == Graph.STATIONS[kind].land)[0]


## The place of a station: the site that the world has for its island, or else level and open ground
## near the middle of it, in the country where its raw things are found.
func _spot(kind: String, sites: Array) -> Dictionary:
	var land := land_of(kind)
	for site: Dictionary in sites:
		if site.get("id", "") == land.site:
			# To the right of whoever comes up to the site, and turned to its middle.
			var aside := Vector3(site.toward[1], 0, -site.toward[0])
			var place := Vector3(site.place[0], 0, site.place[2]) + aside * ASIDE
			place.y = landscape.world.height(place.x, place.z)
			return {at = place, yaw = atan2(-aside.x, -aside.z)}
	var country := []
	for rule: Dictionary in Graph.FOUND.values():
		if rule.land == land.key and rule.has("biomes"):
			country.append_array(rule.biomes.filter(func(b: int) -> bool: return b != 1))
	var best := Vector3(land.about.x, 0, land.about.y)
	var score := INF
	for k in 9000:
		var at := Vector3(land.about.x, 0, land.about.y) + Vector3(cos(k * 2.4), 0, sin(k * 2.4)) * sqrt(k) * 24.0
		at.y = landscape.world.height(at.x, at.z)
		if at.y < 4.0 or at.y > 60.0 or absf(at.z) > 7600.0:
			continue
		var worth := _rough(at) * 200.0 + sqrt(k) * 0.4 + (0.0 if landscape.world.biome(at.x, at.z) in country else 60.0)
		if worth < score and landscape.world.trees_near(at.x, at.z, 5.0).is_empty() and landscape.world.ground(at.x, at.z).w < 9.0:
			score = worth
			best = at
	# The open side looks down the slope, towards whoever comes up from the sea.
	var down := landscape.world.normal(best.x, best.z)
	return {at = best, yaw = atan2(down.x, down.z)}


## Greatest step between the middle of a place and the ground around it, in meters.
func _rough(at: Vector3) -> float:
	var out := 0.0
	for j in 8:
		for r: float in [2.5, 6.0]:
			out = maxf(out, absf(landscape.world.height(at.x + cos(j * PI / 4) * r, at.z + sin(j * PI / 4) * r) - at.y) * 2.5 / r)
	return out


func advance(eye: Vector3, delta: float) -> void:
	_wait -= delta
	if _making != "" and WorkerThreadPool.is_task_completed(_task):
		_raise()
	if _wait > 0.0:
		return
	_wait = 0.5
	for kind: String in all:
		var s: Dictionary = all[kind]
		var away := Crossing.nearest(s.at, eye).distance_to(eye)
		if away < NEAR and s.node == null and _making == "":
			_build(kind)
		elif away > NEAR * 1.2 and s.node:
			s.node.queue_free()
			s.node = null
		if away < KNOWN and not s.known:
			s.known = true
			said.emit("%s, old and half ruined. Your map shows it now." % Graph.STATIONS[kind].name)
		if s.node:
			_show(kind, s)


func _build(kind: String) -> void:
	var facts := Ruins.survey(kind, Transform3D(Basis(Vector3.UP, all[kind].yaw), all[kind].at), landscape)
	_making = kind
	_shapes = {}
	_task = WorkerThreadPool.add_task(Ruins.shape.bind(kind, facts, _shapes))


## Stands the station whose shapes are done.
func _raise() -> void:
	WorkerThreadPool.wait_for_task_completion(_task)
	var s: Dictionary = all[_making]
	s.node = Node3D.new()
	add_child(s.node)
	s.node.global_transform = Transform3D(Basis(Vector3.UP, s.yaw), s.at)
	Ruins.raise(s.node, _shapes)
	_show(_making, s)
	_making = ""


## A game that ends lets the thread end first. The thread asks the main thread to draw for it, so
## that a plain wait here would last forever.
func _exit_tree() -> void:
	if _making != "":
		while not WorkerThreadPool.is_task_completed(_task):
			RenderingServer.force_sync()
			OS.delay_msec(1)
		WorkerThreadPool.wait_for_task_completion(_task)


func _show(kind: String, s: Dictionary) -> void:
	s.node.get_node("mended").visible = s.whole
	s.node.get_node("fallen").visible = not s.whole
	s.node.get_node("loaded").visible = not s.load.is_empty()
	Ruins.burn(kind, s.node, landscape, at_work(s))


func at_work(s: Dictionary) -> bool:
	return not s.load.is_empty() and sky.hours < s.done


func near(kind: String, at: Vector3) -> bool:
	return all[kind].at.distance_to(at) < Graph.STATIONS[kind].room + 3.5


## The station close by, or nothing.
func beside(at: Vector3) -> String:
	for kind: String in all:
		if near(kind, at):
			return kind
	return ""


## Why a station does not take a load now; empty when it does.
func problem(kind: String, at: Vector3) -> String:
	var what: Dictionary = Graph.STATIONS[kind]
	var name: String = what.name.to_lower()
	var s: Dictionary = all[kind]
	if not near(kind, at):
		return "needs the %s, wherever it stands" % name if not s.known else "needs the %s: see the map" % name
	if not s.whole:
		return "the %s must be mended first" % name
	if not s.load.is_empty():
		return "the %s holds a load" % name
	if not s.fuelled:
		return "the %s has no fuel" % name
	return ""


## Loads a station, whose fuel is laid in: `count` pieces will come out of it.
func fill(kind: String, recipe: Dictionary, count: int) -> void:
	var s: Dictionary = all[kind]
	s.load = {key = recipe.key, count = count}
	s.done = sky.hours + recipe.hours
	s.fuelled = Graph.STATIONS[kind].fuel.is_empty()
	if s.node:
		_show(kind, s)


## What the action key does at a station that one looks at. `opened` is called to choose a load.
func offer(player: Player, opened: Callable) -> Dictionary:
	var kind := beside(player.position)
	if kind == "":
		return {}
	var what: Dictionary = Graph.STATIONS[kind]
	var s: Dictionary = all[kind]
	var to: Vector3 = s.at + Vector3(0, what.tall, 0) - player.head()
	if to.normalized().dot(player.eye_forward()) < 0.7:
		return {}
	if not s.whole:
		return _costs("%s, half ruined. Mend it" % what.name, what.mended, player, func() -> void:
			s.whole = true
			s.fuelled = what.fuel.is_empty()
			_done(player, "build", "The %s stands again." % what.name.to_lower()))
	if at_work(s):
		return {text = "%s — %s, %.1f h more" % [what.name, what.does, s.done - sky.hours]}
	if not s.load.is_empty():
		return {text = "Take out: %d × %s" % [s.load.count, Items.ALL[s.load.key].name.to_lower()], act = func() -> void:
			player.gain(s.load.key, int(s.load.count))
			s.load = {}
			_done(player, "gather", "")}
	if not s.fuelled:
		return _costs("%s — lay in the fuel" % what.name, what.fuel, player, func() -> void:
			s.fuelled = true
			_done(player, "gather", ""))
	return {text = "Load the %s" % what.name.to_lower(), act = opened}


func _costs(text: String, needs: Dictionary, player: Player, act: Callable) -> Dictionary:
	var parts: Array[String] = []
	var short := false
	for key: String in needs:
		parts.append("%d %s" % [needs[key], Items.ALL[key].name.to_lower()])
		short = short or not player.has(key, needs[key])
	var out := {text = "%s: %s" % [text, ", ".join(parts)]}
	if short:
		out.text += " (missing)"
	else:
		out.act = func() -> void:
			for key: String in needs:
				player.gain(key, -needs[key])
			act.call()
	return out


func _done(player: Player, deed: String, words: String) -> void:
	if player.body:
		player.body.act(deed)
	landscape.sounds.pick()
	if words != "":
		said.emit(words)
	_wait = 0.0


## Keeps a walker out of the walls of a station.
func push_out(at: Vector3) -> Vector3:
	for kind: String in all:
		var room: float = Graph.STATIONS[kind].room
		var off: Vector3 = at - all[kind].at
		var flat := Vector2(off.x, off.z)
		if absf(off.y) < 2.5 and flat.length() < room:
			flat = flat.normalized() * room if flat.length() > 0.001 else Vector2(room, 0)
			at.x = all[kind].at.x + flat.x
			at.z = all[kind].at.z + flat.y
	return at


## Heat of the stations that burn, 1 beside one.
func warmth(at: Vector3) -> float:
	var kind := beside(at)
	return 0.7 if kind != "" and at_work(all[kind]) and not Graph.STATIONS[kind].fuel.is_empty() else 0.0


func written() -> Dictionary:
	var out := {}
	for kind: String in all:
		var s: Dictionary = all[kind]
		out[kind] = {whole = s.whole, fuelled = s.fuelled, known = s.known, load = s.load, done = s.done}
	return out


func restore(saved: Dictionary) -> void:
	for kind: String in all:
		var s: Dictionary = all[kind]
		var was: Dictionary = saved.get(kind, {})
		s.whole = was.get("whole", false)
		s.fuelled = was.get("fuelled", false)
		s.known = was.get("known", false)
		s.load = was.get("load", {})
		if s.load.has("count"):
			s.load.count = int(s.load.count)
		s.done = was.get("done", 0.0)
