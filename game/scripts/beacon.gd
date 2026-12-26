## A light that stands at night over the highest hill of the first island, in a ring of stones.
class_name Beacon
extends Node3D

## Meters between the points at which the island is looked over.
const CELL := 32.0
const HEIGHT := 1400.0
const STONES := 7
const RING := 4.6

## How bright the light is, 0 by day and 1 at night.
var shine := 0.0

var _world: EmbrumeWorld
var _beam := ShaderMaterial.new()
var _lamp := OmniLight3D.new()
var _stones: Array[Vector3] = []


func setup(world: EmbrumeWorld, beach: Vector3) -> void:
	_world = world
	add_to_group(Crossing.ADRIFT)
	position = _site(summit(island(beach)))
	var quad := QuadMesh.new()
	quad.custom_aabb = AABB(Vector3(-400, -3000, -400), Vector3(800, HEIGHT + 3000, 800))
	_beam.shader = load("res://shaders/beam.gdshader")
	_beam.set_shader_parameter("height", HEIGHT)
	var shaft := MeshInstance3D.new()
	shaft.mesh = quad
	shaft.material_override = _beam
	shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shaft)
	_lamp.position.y = 2.2
	_lamp.light_color = Color(0.62, 0.84, 1.0)
	_lamp.omni_range = 26.0
	_lamp.light_energy = 0.0
	add_child(_lamp)
	var rock := Landscape.plain(Color(0.36, 0.36, 0.35))
	for k in STONES:
		var way := TAU * k / STONES
		var at := position + Vector3(cos(way), 0, sin(way)) * RING
		at.y = world.height(at.x, at.z)
		var stone := MeshInstance3D.new()
		stone.mesh = Shapes.stone(0.62, 40 + k)
		stone.material_override = rock
		add_child(stone)
		var tall := 2.4 + 0.9 * absf(sin(k * 2.3))
		stone.position = at - position + Vector3(0, tall * 0.28, 0)
		stone.basis = Basis.from_euler(Vector3(0.10 * sin(k * 1.7), -way, 0.12 * cos(k * 2.9))).scaled_local(Vector3(0.7, tall, 1.0))
		_stones.append(at)


## The cells of land that hang together with a place, by their numbers east and south.
func island(from: Vector3) -> Array[Vector2i]:
	var first := Vector2i(roundi(from.x / CELL), roundi(from.z / CELL))
	var out: Array[Vector2i] = [first]
	var known := {first: true}
	var next := 0
	# A main island of 40 km² is enough to look for a hill.
	while next < out.size() and out.size() < 40000:
		var cell := out[next]
		next += 1
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var beside := cell + step
			if not known.has(beside) and _world.height(beside.x * CELL, beside.y * CELL) > 0.0:
				known[beside] = true
				out.append(beside)
	return out


func summit(cells: Array[Vector2i]) -> Vector3:
	var best := Vector3(0, -INF, 0)
	for cell in cells:
		var y := _world.height(cell.x * CELL, cell.y * CELL)
		if y > best.y:
			best = Vector3(cell.x * CELL, y, cell.y * CELL)
	return best


## Level ground with few trees near the summit.
func _site(top: Vector3) -> Vector3:
	var best := top
	var score := INF
	for k in 500:
		var at := top + Vector3(cos(k * 2.4), 0, sin(k * 2.4)) * sqrt(k) * 2.0
		at.y = _world.height(at.x, at.z)
		var steep := 0.0
		for j in 8:
			steep = maxf(steep, absf(_world.height(at.x + cos(j * PI / 4) * RING, at.z + sin(j * PI / 4) * RING) - at.y))
		var worth := steep * 3.0 + _world.trees_near(at.x, at.z, RING + 2.0).size() * 2.0 + (top.y - at.y) * 0.3
		if worth < score:
			score = worth
			best = at
	return best


func advance(sky: Sky3D) -> void:
	# A game that takes over from another runs before the light is set up.
	if _world == null:
		return
	var sun := sky.sun_direction(_world.latitude(position.z).x, sky.hours).y
	shine = smoothstep(-0.06, -0.20, sun) * (0.0 if sky.under_water else 1.0)
	get_child(0).visible = shine > 0.001
	_beam.set_shader_parameter("shine", shine)
	_beam.set_shader_parameter("murk", sky.environment.fog_density)
	_lamp.light_energy = 0.6 * shine
	_lamp.position.y = 2.2 - Horizon.sinking_at(position)


## Whether the ground leaves the view free to the light, trees aside: up to 480 m it has its full strength.
func in_sight(eye: Vector3, above := 480.0) -> bool:
	var to := position + Vector3(0, above, 0)
	for k in range(1, 64):
		var at := Horizon.between(eye, to, k / 64.0)
		if at.y < _world.height(at.x, at.z):
			return false
	return true


## Moves a walker out of the stones.
func push_out(at: Vector3) -> Vector3:
	for stone in _stones:
		var away := Vector2(at.x - stone.x, at.z - stone.z)
		if away.length() < 0.8 and absf(at.y - stone.y) < 2.5:
			var out := away.normalized() * 0.8 if away.length() > 0.001 else Vector2(0.8, 0)
			at.x = stone.x + out.x
			at.z = stone.z + out.y
	return at
