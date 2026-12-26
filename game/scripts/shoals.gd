## The fish one can see: a few about the castaway, in the streams and in the shallows.
class_name Shoals
extends Node3D

const MOST := 34
const NEAR := 7.0
const FAR := 30.0
## Side of the cells that the streams are filed in, in meters.
const CELL := 32.0

var landscape: Landscape
## Each has its kind, node, place, way, speed, home, and the `line` and `at` of its stream.
var fish: Array[Dictionary] = []

var _meshes := {}
## Points of the streams by cell: the stream and the point.
var _streams := {}
var _lines: Array = []
var _wait := 0.0
var _random := RandomNumberGenerator.new()


func setup(land: Landscape) -> void:
	landscape = land
	add_to_group(Crossing.CROSSERS)
	_lines = Array(land.world.streams())
	for l in _lines.size():
		var way := 0.0
		for k in _lines[l].size() - 1:
			var p: Vector4 = _lines[l][k]
			var next: Vector4 = _lines[l][k + 1]
			way += Vector2(next.x - p.x, next.z - p.z).length()
			# No fish at the very source, where the water is a trickle.
			if way < Landscape.SPRING * 1.5:
				continue
			_streams.get_or_add(Vector2i(floori(p.x / CELL), floori(p.z / CELL)), []).append(Vector2i(l, k))


## The stream over a place: its level, its width, its line and point; empty beside the streams.
func stream(x: float, z: float) -> Dictionary:
	var best := {}
	var off := INF
	var cell := Vector2i(floori(x / CELL), floori(z / CELL))
	for j in range(-1, 2):
		for i in range(-1, 2):
			for at: Vector2i in _streams.get(cell + Vector2i(i, j), []):
				var a: Vector4 = _lines[at.x][at.y]
				var b: Vector4 = _lines[at.x][at.y + 1]
				var way := Vector2(b.x - a.x, b.z - a.z)
				var t := clampf((Vector2(x, z) - Vector2(a.x, a.z)).dot(way) / maxf(way.length_squared(), 0.001), 0.0, 1.0)
				var p := a.lerp(b, t)
				var away := Vector2(x - p.x, z - p.z).length()
				if away < p.w * 0.5 + 0.5 and away < off:
					off = away
					best = {level = p.y, width = p.w, line = at.x, point = at.y, way = way.normalized()}
	return best


## The water over a place: "sea" or "stream", its level, its depth and the kinds that live in it.
func water(x: float, z: float, time := 0.0) -> Dictionary:
	var ground := landscape.world.height(x, z)
	var warmth := landscape.world.ground(x, z).x
	if ground < -0.35:
		return {water = "sea", level = landscape.sea_height(x, z, time), depth = -ground, kinds = Fish.living("sea", warmth, -ground)}
	var s := stream(x, z)
	if s.is_empty() or s.level - ground < 0.12:
		return {}
	return {water = "stream", level = s.level, depth = s.level - ground, kinds = Fish.living("stream", warmth, s.width), way = s.way}


func mesh(kind: String) -> ArrayMesh:
	if not _meshes.has(kind):
		_meshes[kind] = Fish.mesh(kind)
	return _meshes[kind]


func add(kind: String, at: Vector3, home: Dictionary) -> Dictionary:
	var node := MeshInstance3D.new()
	node.mesh = mesh(kind)
	node.visibility_range_end = 45.0
	add_child(node)
	var one := {
		kind = kind, node = node, at = at, yaw = _random.randf() * TAU, speed = 0.1, aim = at, wait = _random.randf() * 3.0,
		beat = _random.randf(), water = home.water, way = home.get("way", Vector2.ZERO), lured = false, scared = 0.0,
		scale = _random.randf_range(0.75, 1.15),
	}
	fish.append(one)
	return one


func cross(by: Vector3) -> void:
	for one in fish:
		for key: String in ["at", "aim", "last"]:
			if one.has(key):
				one[key] += by
		one.node.global_position += by


func follow(eye: Vector3, feet: Vector3, pace: float, time: float, delta: float) -> void:
	_wait -= delta
	if _wait < 0.0:
		_wait = 0.25
		_stock(eye, time)
	for one in fish.duplicate():
		_swim(one, feet, pace, time, delta)
		if one.at.distance_to(eye) > FAR + 14.0 and not one.lured:
			one.node.queue_free()
			fish.erase(one)


## Tries one place around the eye, and puts there some of what lives in it.
func _stock(eye: Vector3, time: float) -> void:
	if fish.size() >= MOST:
		return
	for tries in 6:
		var a := _random.randf() * TAU
		# The first ones may be close: afterwards they come from farther away.
		var r := _random.randf_range(NEAR if fish.size() < 8 else 16.0, FAR)
		var x := eye.x + cos(a) * r
		var z := eye.z + sin(a) * r
		# Streams are narrow: look for the closest one instead of hoping to hit it.
		if landscape.world.height(x, z) > 0.0:
			var near: Array = _streams.get(Vector2i(floori(x / CELL), floori(z / CELL)), [])
			if near.is_empty():
				continue
			var at: Vector2i = near[_random.randi() % near.size()]
			var p: Vector4 = _lines[at.x][at.y].lerp(_lines[at.x][at.y + 1], _random.randf())
			x = p.x + _random.randf_range(-0.3, 0.3) * p.w
			z = p.z + _random.randf_range(-0.3, 0.3) * p.w
			if Vector2(x - eye.x, z - eye.z).length() < 5.0:
				continue
		var here := water(x, z, time)
		if here.is_empty() or here.kinds.is_empty() or here.depth > 25.0:
			continue
		var kind := Fish.pick(here.kinds, _random.randf())
		for k in _random.randi_range(1, Fish.ALL[kind].school):
			var spread := 0.35 if here.water == "stream" else 0.9
			var at := Vector3(x + _random.randfn(0, spread), here.level - minf(here.depth * _random.randf_range(0.35, 0.8), 3.0), z + _random.randfn(0, spread))
			var room := water(at.x, at.z, time)
			if not room.is_empty() and room.depth > 0.12 and fish.size() < MOST:
				add(kind, at, here)
		return


func _swim(one: Dictionary, feet: Vector3, pace: float, time: float, delta: float) -> void:
	var size: float = Fish.ALL[one.kind].size * one.scale
	var here := water(one.at.x, one.at.z, time)
	if here.is_empty():
		one.aim = one.get("last", one.at)
		one.at = one.aim
		one.wait = 0.0
		return
	one.last = one.at
	one.wait -= delta
	one.scared = maxf(one.scared - delta, 0.0)
	var off: Vector3 = one.at - feet
	if off.length() < 1.6 + pace * 0.9 and not one.lured:
		one.scared = 1.2
		one.aim = one.at + Vector3(off.x, 0, off.z).normalized() * 5.0
	elif one.wait < 0.0 and not one.lured:
		one.wait = _random.randf_range(1.5, 6.0)
		var roam := 0.8 if one.water == "stream" else 4.0
		one.aim = one.at + Vector3(_random.randfn(0, roam), _random.randfn(0, 0.2), _random.randfn(0, roam))
	var to: Vector3 = one.aim - one.at
	var flat := Vector2(to.x, to.z).length()
	var want := 0.0
	if one.scared > 0.0:
		want = 7.0 * size + 1.2
	elif flat > 0.15:
		want = clampf(flat, 0.0, 1.0) * (1.6 * size + 0.15)
	one.speed = lerpf(one.speed, want, 1.0 - exp(-4.0 * delta))
	# At rest, a fish of the stream faces the current.
	var heading: float = atan2(-to.x, -to.z) if flat > 0.15 else atan2(one.way.x, one.way.y) if one.water == "stream" else one.yaw
	one.yaw = lerp_angle(one.yaw, heading, 1.0 - exp(-(9.0 if one.scared > 0.0 else 2.5) * delta))
	var next: Vector3 = one.at + Vector3(-sin(one.yaw), 0, -cos(one.yaw)) * one.speed * delta
	var there := water(next.x, next.z, time)
	if there.is_empty() or there.depth < minf(0.15 + size * 0.3, 0.6):
		one.aim = one.at - Vector3(-sin(one.yaw), 0, -cos(one.yaw))
		one.scared = 0.0
		next = one.at
		there = here
	var deep: float = there.level - there.depth
	next.y = lerpf(next.y, clampf(one.aim.y, deep + size * 0.16, there.level - size * 0.16 - 0.03), 1.0 - exp(-2.0 * delta))
	next.y = maxf(next.y, deep + size * 0.12)
	one.at = next
	var labour: float = one.speed / size
	if one.water == "stream":
		labour += 1.2
	one.beat = fposmod(one.beat + (0.5 + 0.8 * labour) * delta, 1.0)
	one.node.set_instance_shader_parameter("beat", one.beat)
	one.node.set_instance_shader_parameter("effort", clampf(0.35 + 0.25 * labour, 0.35, 1.2))
	one.node.global_transform = Transform3D(Basis(Vector3.UP, one.yaw).scaled(Vector3.ONE * one.scale), next)


## A fish of a kind that comes to the hook: the closest one, or a new one from a little way off.
func lure(kind: String, at: Vector3, time: float) -> Dictionary:
	var best := {}
	var near := 14.0
	for one in fish:
		if one.kind == kind and one.at.distance_to(at) < near:
			near = one.at.distance_to(at)
			best = one
	if best.is_empty():
		for k in 24:
			var a := k * 2.4
			var from := at + Vector3(cos(a), 0, sin(a)) * (6.0 - k * 0.22)
			var here := water(from.x, from.z, time)
			if not here.is_empty() and here.depth > 0.15:
				best = add(kind, Vector3(from.x, here.level - here.depth * 0.6, from.z), here)
				break
	if not best.is_empty():
		best.lured = true
		best.aim = at + Vector3(0, -0.25, 0)
	return best


func forget(one: Dictionary, caught: bool) -> void:
	if one.is_empty():
		return
	one.lured = false
	if caught:
		one.node.queue_free()
		fish.erase(one)
	else:
		one.scared = 2.0
		one.aim = one.at + Vector3(_random.randfn(0, 1), 0, _random.randfn(0, 1)).normalized() * 8.0
