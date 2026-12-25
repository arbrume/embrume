## The deer of the islands: a herd in some of the cells of a coarse grid, of a kind that suits the
## biome. They graze, walk, listen, and flee from what they see, hear or smell.
class_name Herds
extends Node3D

signal said(text: String)

## Side of a cell in meters, and the distance at which its herd shows and goes.
const CELL := 220.0
const SHOW := 260.0
const HIDE := 340.0
const MOST := 14
## Share of the cells of a fitting biome that hold a herd; days until a hunted herd grows back.
const SHARE := 0.55
const REGROW := 4.0
## Names of `Biome::ALL`.
const BIOMES: Array[String] = ["Sea", "Beach", "Tundra", "Boreal", "TemperateRainforest", "TemperateForest", "Mediterranean",
	"Steppe", "Savanna", "TropicalDryForest", "TropicalRainforest", "Wetland", "Rock", "Snow", "Ice"]

var landscape: Landscape
var sky: Sky3D
var player: Player
## Deer killed by cell: how many, and the hour of the last.
var killed := {}
## Each has its node, cell, place, yaw, speed, mood, aim and health.
var deer: Array[Dictionary] = []

var _out := {}
var _wait := 0.0
var _spears: Array[Dictionary] = []
var _spear_mesh: ArrayMesh


func setup(land: Landscape, air: Sky3D, who: Player) -> void:
	landscape = land
	sky = air
	player = who
	_spear_mesh = Player.spear_mesh(land.wood_material("cut"), Landscape.plain(Color(0.45, 0.36, 0.22)))


## The herd of a cell: its kind, its number and its place; empty for none. Always the same.
func herd(cell: Vector2i) -> Dictionary:
	var dice := func(what: int) -> float: return float(hash(Vector3i(cell.x, cell.y, 4100 + what)) & 0xffffff) / 16777216.0
	if dice.call(0) > SHARE:
		return {}
	for tries in 6:
		var x: float = (cell.x + 0.15 + 0.7 * dice.call(10 + tries)) * CELL
		var z: float = (cell.y + 0.15 + 0.7 * dice.call(20 + tries)) * CELL
		if not _walkable(x, z):
			continue
		var biome := BIOMES[landscape.world.biome(x, z)]
		var kinds := {}
		for kind: String in Deer.ALL:
			if Deer.ALL[kind].biomes.has(biome):
				kinds[kind] = Deer.ALL[kind].biomes[biome]
		if kinds.is_empty():
			return {}
		var kind := Fish.pick(kinds, dice.call(1))
		var range_of: Array = Deer.ALL[kind].herd
		return {kind = kind, count = range_of[0] + floori(dice.call(2) * (range_of[1] - range_of[0] + 1)), at = Vector3(x, 0, z)}
	return {}


func _walkable(x: float, z: float) -> bool:
	return landscape.world.height(x, z) > 1.2 and landscape.world.normal(x, z).y > 0.80 and landscape.world.ground(x, z).w < 15.0 and not landscape.world.bare(x, z)


func follow(eye: Vector3, delta: float) -> void:
	_wait -= delta
	if _wait < 0.0:
		_wait = 0.7
		_stream(eye)
	for one in deer.duplicate():
		_live(one, eye, delta)
	_fly(delta)


func _stream(eye: Vector3) -> void:
	for one in deer.duplicate():
		if one.at.distance_to(eye) > HIDE and one.mood != "dead" or one.mood == "dead" and one.at.distance_to(eye) > 90.0:
			one.node.queue_free()
			deer.erase(one)
			if not deer.any(func(d: Dictionary) -> bool: return d.cell == one.cell):
				_out.erase(one.cell)
	var middle := Vector2i(floori(eye.x / CELL), floori(eye.z / CELL))
	for j in range(-1, 2):
		for i in range(-1, 2):
			var cell := middle + Vector2i(i, j)
			if _out.has(cell):
				continue
			var here := herd(cell)
			if here.is_empty():
				_out[cell] = false
				continue
			var off := Vector2(here.at.x - eye.x, here.at.z - eye.z).length()
			if off > SHOW or deer.size() + here.count > MOST:
				continue
			_out[cell] = true
			_bring(cell, here, eye)
	for cell: Vector2i in _out.keys():
		if not _out[cell] and maxi(absi(cell.x - middle.x), absi(cell.y - middle.y)) > 2:
			_out.erase(cell)


func _bring(cell: Vector2i, here: Dictionary, eye: Vector3) -> void:
	var gone: Dictionary = killed.get("%d,%d" % [cell.x, cell.y], {})
	if not gone.is_empty() and sky.hours - gone.hour > REGROW * 24.0:
		killed.erase("%d,%d" % [cell.x, cell.y])
		gone = {}
	for k in int(here.count) - int(gone.get("count", 0)):
		var a := k * 2.4
		var at: Vector3 = here.at + Vector3(cos(a), 0, sin(a)) * (2.0 + 2.4 * sqrt(k)) * (0.6 + Deer.ALL[here.kind].size)
		if _walkable(at.x, at.z) and Vector2(at.x - eye.x, at.z - eye.z).length() > 25.0:
			add(here.kind, at, k == 0, cell)


func add(kind: String, at: Vector3, male: bool, cell := Vector2i(1 << 20, 0)) -> Dictionary:
	var node := Deer.new()
	add_child(node)
	node.setup(kind, male, landscape.world)
	at.y = landscape.world.height(at.x, at.z)
	var one := {
		node = node, cell = cell, at = at, yaw = randf() * TAU, speed = 0.0, mood = "graze", aim = at, wait = randf() * 6.0,
		home = at, fear = 0.0, health = 40.0 * Deer.ALL[kind].size, late = 0.0,
	}
	node.global_position = at
	node.answer = _struck.bind(one)
	node.add_to_group(Blows.GROUP)
	node.mover.settle(at, one.yaw)
	node.pose(0.001, at, one.yaw, one.mood)
	deer.append(one)
	return one


## How much a deer notices, at 1 it flees: by sight, by the noise of steps, by the smell on the wind.
func notice(one: Dictionary) -> float:
	var off: Vector3 = player.position - one.at
	var away := off.length()
	var pace := Vector2(player.velocity.x, player.velocity.z).length()
	var ahead := Vector3(-sin(one.yaw), 0, -cos(one.yaw)).dot(off.normalized())
	var light := lerpf(0.35, 1.0, sky.day_light())
	# Eyes on the sides of the head see nearly all around, but not a slow walker far away.
	var sight := (18.0 + 14.0 * pace) * light * (1.0 if ahead > -0.85 else 0.3)
	if one.mood == "graze":
		sight *= 0.7
	var noise := 5.0 + 6.0 * pace
	var blows := Vector3(sky.wind.x, 0, sky.wind.y)
	var smell := 0.0
	if blows.length() > 0.5 and blows.normalized().dot(-off.normalized()) > 0.8:
		smell = 55.0
	return maxf(maxf(sight, noise), smell) / maxf(away, 0.1)


func _live(one: Dictionary, eye: Vector3, delta: float) -> void:
	var node: Deer = one.node
	if one.mood == "dead":
		if node.mover.fallen < 1.0 or one.late < 1.0:
			one.late += delta
			node.pose(delta, one.at, one.yaw, "dead")
		return
	var alarm := notice(one)
	one.fear = move_toward(one.fear, 1.0 if alarm > 1.0 else 0.0, delta * (2.2 if alarm > 1.0 else 0.10))
	var top: float = 11.0 * sqrt(Deer.ALL[node.kind].size / 1.2)
	if one.fear > 0.8 and one.mood != "flee":
		_scatter(one)
	elif one.mood == "flee":
		if one.fear < 0.35:
			one.mood = "alert"
			one.wait = randf_range(2.0, 5.0)
			one.home = one.at
	elif alarm > 0.45:
		one.mood = "alert"
		one.wait = randf_range(1.5, 4.0)
	one.wait -= delta
	var to: Vector3 = one.aim - one.at
	to.y = 0.0
	if one.mood == "flee":
		if to.length() < 6.0 or one.wait < 0.0:
			_scatter(one)
	elif one.wait < 0.0:
		one.mood = "graze" if randf() < 0.7 else "alert"
		one.wait = randf_range(4.0, 14.0)
		if randf() < 0.55:
			var a := randf() * TAU
			var step: Vector3 = one.home + Vector3(cos(a), 0, sin(a)) * randf_range(2.0, 16.0)
			if _walkable(step.x, step.z):
				one.aim = step
				one.mood = "walk"
	var want := 0.0
	if one.mood == "flee":
		want = top
	elif one.mood == "walk":
		want = minf(0.9, to.length())
		if to.length() < 0.5:
			one.mood = "graze"
	one.speed = lerpf(one.speed, want, 1.0 - exp(-(2.6 if one.mood == "flee" else 3.0) * delta))
	if one.speed > 0.05:
		var heading := atan2(-to.x, -to.z)
		var round_tree := _steer(one, heading)
		one.yaw = lerp_angle(one.yaw, round_tree, 1.0 - exp(-(5.0 if one.mood == "flee" else 2.0) * delta))
		var next: Vector3 = one.at + Vector3(-sin(one.yaw), 0, -cos(one.yaw)) * one.speed * delta
		if _walkable(next.x, next.z):
			one.at = next
		else:
			one.aim = one.at - (next - one.at).normalized().rotated(Vector3.UP, randf_range(-1.2, 1.2)) * 25.0
			one.speed *= 0.5
	var ground := landscape.world.height(one.at.x, one.at.z)
	one.at.y = lerpf(one.at.y, ground, 1.0 - exp(-14.0 * delta)) if absf(one.at.y - ground) < 2.0 else ground
	var far: float = one.at.distance_to(eye)
	one.late += delta
	# Far away, a few pictures of the movement per second do.
	if far < 70.0 or far < 320.0 and one.late > far / 3000.0:
		node.mover.look = player.position + Vector3(0, 1.5, 0) if one.mood == "alert" and alarm > 0.45 else null
		node.pose(one.late, one.at, one.yaw, one.mood)
		one.late = 0.0


## Away from the danger, the herd after the first that runs.
func _scatter(one: Dictionary) -> void:
	var off: Vector3 = one.at - player.position
	off.y = 0.0
	for tries in 8:
		var way := off.normalized().rotated(Vector3.UP, randf_range(-0.5, 0.5) * (1.0 + tries * 0.5))
		var aim: Vector3 = one.at + way * randf_range(45.0, 90.0)
		if _walkable(aim.x, aim.z):
			one.aim = aim
			break
	one.mood = "flee"
	one.wait = randf_range(3.0, 6.0)
	for other in deer:
		if other.cell == one.cell and other.mood != "flee" and other.mood != "dead" and other.at.distance_to(one.at) < 40.0:
			other.fear = maxf(other.fear, 0.9)


## A heading that goes round the trunk in the way.
func _steer(one: Dictionary, heading: float) -> float:
	var way := Vector2(-sin(heading), -cos(heading))
	var reach: float = 1.5 + one.speed * 0.5
	for t in landscape.world.trees_near(one.at.x + way.x * reach * 0.5, one.at.z + way.y * reach * 0.5, reach * 0.5 + 0.8):
		if t.z < 3.0:
			continue
		var off := Vector2(t.x - one.at.x, t.y - one.at.z)
		var along := off.dot(way)
		var aside := off.x * way.y - off.y * way.x
		if along > 0.0 and along < reach and absf(aside) < 0.8:
			return heading + (0.7 if aside < 0.0 else -0.7)
	return heading


## Throws the spear in the hand.
func throw(from: Vector3, forward: Vector3) -> bool:
	if not player.owns("spear"):
		return false
	var bronze := player.bronze("spear")
	player.gain("bronze_spear" if bronze else "spear", -1)
	var node := MeshInstance3D.new()
	node.mesh = _spear_mesh
	if bronze:
		node.set_surface_override_material(node.mesh.get_surface_count() - 1, Player.bronze_metal())
	add_child(node)
	_spears.append({node = node, at = from + forward * 0.6, way = forward * 19.0 + Vector3.UP * 1.2, stuck = false, bronze = bronze})
	return true


func _fly(delta: float) -> void:
	for s in _spears:
		if s.stuck:
			continue
		var was: Vector3 = s.at
		s.way.y -= 9.81 * delta
		s.at += s.way * delta
		var prey := Blows.between(get_tree().get_nodes_in_group(Blows.GROUP), was, s.at)
		if prey:
			var chest: Vector3 = prey.middle()
			landscape.sounds.hit(-3.0)
			Fighting.mark(self, chest)
			prey.struck(Blows.THROWN * (Blows.BRONZE if s.bronze else 1.0), was)
			s.stuck = true
			s.at = chest + Vector3(1.0, 0, 0)
			s.at.y = landscape.ground_at(s.at) + 0.25
		var ground := landscape.ground_at(s.at)
		if not s.stuck and (s.at.y < ground + 0.35 or landscape.buried(s.at)):
			s.at.y = maxf(s.at.y, ground + 0.35) if landscape.cave.holds(s.at) else ground + 0.35
			s.stuck = true
		_lay(s)


func _lay(s: Dictionary) -> void:
	var up: Vector3 = s.way.normalized()
	var side := up.cross(Vector3.UP).normalized() if absf(up.y) < 0.98 else Vector3.RIGHT
	s.node.global_transform = Transform3D(Basis(side, up, side.cross(up)), s.at)


## A blow on a deer: it falls, or runs with the wound.
func _struck(amount: float, _from: Vector3, one: Dictionary) -> void:
	one.health -= amount
	if one.health > 0.0:
		one.fear = 1.0
		_scatter(one)
		return
	one.mood = "dead"
	one.node.remove_from_group(Blows.GROUP)
	one.late = 0.0
	one.node.mover.topple(1.0 if randf() < 0.5 else -1.0)
	said.emit("%s down." % Deer.ALL[one.node.kind].name)
	var name := "%d,%d" % [one.cell.x, one.cell.y]
	killed[name] = {count = int(killed.get(name, {}).get("count", 0)) + 1, hour = sky.hours}
	for other in deer:
		if other.mood != "dead" and other.at.distance_to(one.at) < 60.0:
			other.fear = 1.0


## What the action key does with a spear on the ground or a dead deer that one looks at.
func offer(eye: Vector3, forward: Vector3) -> Dictionary:
	for s in _spears:
		var to: Vector3 = s.at - eye
		if s.stuck and to.length() < 3.2 and to.normalized().dot(forward) > 0.88:
			return {text = "Take: spear", act = func() -> void:
				player.gain("bronze_spear" if s.bronze else "spear")
				s.node.queue_free()
				_spears.erase(s)}
	for one in deer:
		var to: Vector3 = one.at + Vector3(0, 0.3, 0) - eye
		if one.mood == "dead" and to.length() < 3.6 and to.normalized().dot(forward) > 0.75:
			return {text = "Take the meat and the hide", act = func() -> void:
				player.gain("venison", Deer.ALL[one.node.kind].meat)
				player.gain("hide")
				player.body.act("gather")
				one.node.queue_free()
				deer.erase(one)}
		if one.mood != "dead" and to.length() < 60.0 and (one.at + Vector3(0, 0.9 * one.node.scale.y, 0) - eye).normalized().dot(forward) > 0.998:
			return {text = "%s, %s" % [Deer.ALL[one.node.kind].name, Deer.ALL[one.node.kind].latin]}
	return {}
