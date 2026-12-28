## What the animals of other islands share (`Wolves`, `SabreCats`, `Mammoths`): where they live, how they get about,
## how they are drawn, struck and skinned. What they want is decided by each kind in `_live`.
##
## The map is cut into cells; the seed and the cell alone tell whether some live there, and how many.
## None live on the island where the game begins.
class_name Hunters
extends Node3D

signal said(text: String)

const CELL := 512.0
## Days until a cell where some were killed has all of them again.
const REGROW := 8.0
## Step of the walk over the first island, in meters.
const COARSE := 64.0

var landscape: Landscape
var sky: Sky3D
var player: Player
var bears: Bears
## The kind (`Beasts.ALL`), its share of the cells of a biome, how many, and their health in points.
var kind := ""
var biomes := {}
var count := [1, 1]
var health := 45.0
## Meters from which they come and go, meters between them, and how far from a wall their middle stays.
var shown := 230.0
var hidden := 330.0
var spread := 3.0
var wide := 0.28
## The voice when it is struck, and its pitch.
var cry := "bear_growl"
var pitch := 1.7
## Each is a dictionary: `at`, `yaw`, `speed`, `want` (the speed it asks for), `aim`, `mood`, `wait`,
## `health`, `home`, `cell`, and `late`, the seconds since it was last drawn.
var animals: Array[Dictionary] = []

var _out := {}
var _wait := 0.0
var _beach := Vector3.ZERO
var _voices := {}

static var _first := {}
static var _first_of := Vector3.INF


func setup(land: Landscape, air: Sky3D, who: Player, others: Bears, beach: Vector3) -> void:
	landscape = land
	sky = air
	player = who
	bears = others
	_beach = beach
	add_to_group(Bears.OFFERS)
	add_to_group(Crossing.CROSSERS)
	said.connect(func(text: String) -> void: bears.said.emit(text))


## The other side of the seam.
func cross(by: Vector3) -> void:
	for one in animals:
		for key: String in ["at", "aim", "home"]:
			one[key] += by
		one.node.mover.settle(one.at, one.yaw)
	_out.clear()
	for one in animals:
		one.cell += Vector2i(roundi(by.x / CELL), 0)
		_out[one.cell] = true


## Whether a place belongs to the island where the game begins.
func _on_first_island(at: Vector3) -> bool:
	if _first_of != _beach:
		_first_of = _beach
		_first = {Vector2i(roundi(_beach.x / COARSE), roundi(_beach.z / COARSE)): true}
		var open: Array = _first.keys()
		while not open.is_empty():
			var cell: Vector2i = open.pop_back()
			for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var to := cell + step
				if not _first.has(to) and landscape.world.height(to.x * COARSE, to.y * COARSE) > 0.0:
					_first[to] = true
					open.append(to)
	var cell := Vector2i(roundi(at.x / COARSE), roundi(at.z / COARSE))
	for x in range(-2, 3):
		for y in range(-2, 3):
			if _first.has(cell + Vector2i(x, y)):
				return true
	return false


## Those who live in a cell, as {count, at}, or nothing.
func den(cell: Vector2i) -> Dictionary:
	var here := Vector2i(posmod(cell.x, roundi(EmbrumeWorld.size().x / CELL)), cell.y)
	var dice := func(k: int) -> float: return float(hash([here, kind, k, landscape.world.seed()]) & 0xffff) / 65536.0
	for tries in 6:
		var x: float = (cell.x + dice.call(10 + tries)) * CELL
		var z: float = (cell.y + dice.call(20 + tries)) * CELL
		if absf(z) > EmbrumeWorld.size().y * 0.5 - 50.0 or not bears.herds._walkable(x, z):
			continue
		var biome: String = Herds.BIOMES[landscape.world.biome(x, z)]
		if dice.call(1) > biomes.get(biome, 0.0) or _on_first_island(Vector3(x, 0, z)):
			return {}
		return {count = count[0] + floori(dice.call(2) * (count[1] - count[0] + 1)), at = Vector3(x, landscape.world.height(x, z), z)}
	return {}


func follow(delta: float) -> void:
	_wait -= delta
	if _wait < 0.0:
		_wait = 0.9
		_stream()
	_think(delta)
	for one in animals.duplicate():
		if one.mood != "dead":
			_live(one, delta)
			_move(one, delta)
		_draw(one, delta)
	if wide > 0.5:
		_crowd()


## Large ones are not walked through.
func _crowd() -> void:
	for one in animals:
		if one.at.distance_squared_to(player.position) > 25.0 or one.node.act == "gore":
			continue
		var along := Vector3(-sin(one.yaw), 0, -cos(one.yaw))
		for part: float in [-1.1, 0.2, 1.4]:
			var off: Vector3 = (player.position - one.at - along * part) * Vector3(1, 0, 1)
			if off.length() < wide + 0.25 and off.length() > 0.01:
				player.position += off.normalized() * (wide + 0.25 - off.length())


func _stream() -> void:
	var eye := player.position
	for one in animals.duplicate():
		if one.at.distance_to(eye) > hidden and one.cell.x < 1 << 19:
			one.node.queue_free()
			animals.erase(one)
			if _empty(one.cell):
				_out.erase(one.cell)
	var middle := Vector2i(floori(eye.x / CELL), floori(eye.z / CELL))
	for j in range(-1, 2):
		for i in range(-1, 2):
			var cell := middle + Vector2i(i, j)
			if _out.has(cell):
				continue
			var here := den(cell)
			if here.is_empty():
				_out[cell] = false
				continue
			if Vector2(here.at.x - eye.x, here.at.z - eye.z).length() > shown:
				continue
			_out[cell] = true
			var gone: Dictionary = bears.killed.get(_name(cell), {})
			if not gone.is_empty() and sky.hours - gone.hour > REGROW * 24.0:
				bears.killed.erase(_name(cell))
				gone = {}
			for k in int(here.count) - int(gone.get("count", 0)):
				var at: Vector3 = here.at + Vector3(cos(k * 2.4), 0, sin(k * 2.4)) * spread * sqrt(k)
				if bears.herds._walkable(at.x, at.z) and at.distance_to(eye) > 45.0:
					add(at, cell)
	for cell: Vector2i in _out.keys():
		if maxi(absi(cell.x - middle.x), absi(cell.y - middle.y)) > 2 and _empty(cell):
			_out.erase(cell)


## Whether no animal of a cell is about, wherever it went.
func _empty(cell: Vector2i) -> bool:
	return not animals.any(func(one: Dictionary) -> bool: return one.cell == cell)


## Name of a cell in the list of the dead.
func _name(cell: Vector2i) -> String:
	return "%s %d,%d" % [kind, posmod(cell.x, roundi(EmbrumeWorld.size().x / CELL)), cell.y]


func add(at: Vector3, cell := Vector2i(1 << 20, 0)) -> Dictionary:
	at.y = landscape.world.height(at.x, at.z)
	var node := Bear.new()
	add_child(node)
	node.setup(kind, landscape.world)
	var voice := AudioStreamPlayer3D.new()
	voice.unit_size = 9.0
	voice.max_distance = hidden
	voice.position = Vector3(0, 0.8, -0.7) * node.scale.y
	node.add_child(voice)
	var one := {
		node = node, voice = voice, cell = cell, at = at, home = at, aim = at, yaw = randf() * TAU, speed = 0.0, want = 0.0, mood = "roam",
		wait = randf_range(1.0, 8.0), health = health, late = 0.0, landed = false, blind = 0.0,
	}
	node.answer = _struck.bind(one)
	node.add_to_group(Blows.GROUP)
	node.mover.settle(at, one.yaw)
	node.pose(0.001, at, one.yaw, "walk")
	animals.append(one)
	return one


func _voice(one: Dictionary, sound: String, pitch: float) -> void:
	if not _voices.has(sound):
		_voices[sound] = load("res://sounds/%s.wav" % sound)
	one.voice.stream = _voices[sound]
	one.voice.pitch_scale = pitch * randf_range(0.94, 1.06)
	one.voice.play()


## What all of them do together.
func _think(_delta: float) -> void:
	pass


## What one of them wants: sets its `mood`, `aim` and `want`.
func _live(_one: Dictionary, _delta: float) -> void:
	pass


## What a blow that did not kill does to it.
func _hurt(_one: Dictionary, _from: Vector3) -> void:
	pass


func _lost(_one: Dictionary) -> void:
	pass


func _struck(amount: float, from: Vector3, one: Dictionary) -> void:
	if one.mood == "dead":
		return
	one.health -= amount
	bears.player.fighting.struck(Beasts.ALL[kind].name, one, health)
	_voice(one, cry, pitch)
	if one.health > 0.0:
		one.node.perform("flinch")
		_hurt(one, from)
		return
	one.mood = "dead"
	one.late = 0.0
	one.node.act = ""
	one.node.remove_from_group(Blows.GROUP)
	one.node.mover.topple(1.0 if randf() < 0.5 else -1.0)
	said.emit("%s down." % Beasts.ALL[kind].name)
	if one.cell.x < 1 << 19:
		var name := _name(one.cell)
		bears.killed[name] = {count = int(bears.killed.get(name, {}).get("count", 0)) + 1, hour = sky.hours}
	_lost(one)


## A strike of its teeth: lands once per action, on whoever is before it.
func _bites(one: Dictionary, harm: float, reach: float) -> bool:
	if not one.node.hits() or one.landed:
		return false
	var to: Vector3 = (player.position - one.at) * Vector3(1, 0, 1)
	if to.length() > reach or to.normalized().dot(Vector3(-sin(one.yaw), 0, -cos(one.yaw))) < 0.3 or absf(player.position.y - one.at.y) > 1.6:
		return false
	one.landed = true
	player.hurt(harm, one.at, "a %s" % Beasts.ALL[kind].name.to_lower())
	return true


## Whether somebody can be reached on foot.
func _reachable() -> bool:
	return player.boat == null and not player.swimming


## Meters from the player to the closest flame: a fire, or a torch at night.
func _flames_near(at: Vector3) -> float:
	return bears.flames(at).away


## How much the player looks towards a place: 1 straight at it, -1 away from it.
func _watched(at: Vector3) -> float:
	var to := (at - player.position) * Vector3(1, 0, 1)
	return to.normalized().dot(Vector3(-sin(player.yaw), 0, -cos(player.yaw)))


## A place `reach` meters away from danger that can be walked to.
func _away(one: Dictionary, from: Vector3, reach: float) -> void:
	var off: Vector3 = (one.at - from) * Vector3(1, 0, 1)
	for tries in 12:
		var way := off.normalized().rotated(Vector3.UP, randf_range(-0.4, 0.4) * (1.0 + tries * 0.5))
		var aim: Vector3 = one.at + way * reach * randf_range(0.8, 1.2)
		if bears.herds._walkable(aim.x, aim.z):
			one.aim = aim
			return


## Strolls about its home, with rests.
func _stroll(one: Dictionary, reach: float) -> void:
	one.want = 1.0 if one.at.distance_to(one.aim) > 1.2 else 0.0
	if one.wait < 0.0:
		one.wait = randf_range(6.0, 22.0)
		var a := randf() * TAU
		var aim: Vector3 = one.home + Vector3(cos(a), 0, sin(a)) * randf_range(4.0, reach)
		if randf() < 0.6 and bears.herds._walkable(aim.x, aim.z):
			one.aim = aim


func _move(one: Dictionary, delta: float) -> void:
	one.wait -= delta
	var to: Vector3 = (one.aim - one.at) * Vector3(1, 0, 1)
	var left := to.length()
	var want: float = one.want
	if one.node.act in ["snarl", "howl", "crouch", "smell", "feed", "trumpet"] or left < 0.3:
		want = 0.0
	one.speed = lerpf(one.speed, minf(want, maxf(left * 2.0, 0.4)) if want > 0.0 else 0.0, 1.0 - exp(-(4.0 if want > one.speed else 6.0) * delta))
	if one.speed > 0.05 and left > 0.05:
		var heading := bears.herds._steer(one, atan2(-to.x, -to.z)) if left > 3.0 else atan2(-to.x, -to.z)
		one.yaw = lerp_angle(one.yaw, heading, 1.0 - exp(-(7.0 if one.speed > 3.0 else 3.0) * delta))
	_step(one, Vector3(-sin(one.yaw), 0, -cos(one.yaw)) * one.speed * delta)


func _step(one: Dictionary, by: Vector3) -> void:
	var next: Vector3 = one.at + by
	var held := next
	var building := player.crafting.building
	if one.at.distance_to(player.position) < 80.0:
		held = building.push_out(next, wide)
	if bears.herds._walkable(held.x, held.z) and held.distance_to(next) < 0.6:
		one.at = held
	else:
		one.speed *= 0.5
		one.blind += 1.0
		if one.blind > 20.0:
			one.blind = 0.0
			_away(one, next, 15.0)
	var ground := building.stand(one.at, landscape.world.height(one.at.x, one.at.z))
	one.at.y = ground


## Turns on the spot towards a place.
func _face(one: Dictionary, at: Vector3, quick: float, delta: float) -> void:
	one.yaw = lerp_angle(one.yaw, atan2(-(at.x - one.at.x), -(at.z - one.at.z)), 1.0 - exp(-quick * delta))


## How it holds itself: a mood of `Bear.pose`.
func _bearing(_one: Dictionary) -> String:
	return "walk"


func _draw(one: Dictionary, delta: float) -> void:
	var node: Bear = one.node
	var eye := get_viewport().get_camera_3d().global_position
	var far: float = one.at.distance_to(eye)
	one.late += delta
	node.visible = far < hidden
	if far > 70.0 and one.late < far / 3000.0 or one.mood == "dead" and node.mover.fallen >= 1.0 and one.late < 2.0:
		return
	node.mover.look = player.position + Vector3(0, 1.3, 0) if one.mood not in ["roam", "leave", "dead"] and far < 60.0 else null
	node.comb(far)
	node.pose(one.late, one.at, one.yaw, "dead" if one.mood == "dead" else _bearing(one))
	one.late = 0.0


## What the action key does with a dead one that one looks at.
func offer(eye: Vector3, forward: Vector3) -> Dictionary:
	var what: Dictionary = Beasts.ALL[kind]
	for one in animals:
		var to: Vector3 = one.at + Vector3(0, 0.3, 0) - eye
		if one.mood == "dead" and to.length() < 3.6 and to.normalized().dot(forward) > 0.75:
			return {text = "Take the meat and the hide", act = func() -> void:
				player.gain("venison", what.meat)
				player.gain("hide", what.hides)
				player.body.act("gather")
				one.node.queue_free()
				animals.erase(one)}
		if one.mood != "dead" and to.length() < 60.0 and (one.node.middle() - eye).normalized().dot(forward) > 0.997:
			return {text = "%s, %s" % [what.name, what.latin]}
	return {}
