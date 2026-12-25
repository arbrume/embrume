## What floats before the shelves of ice: draws the floes and icebergs, and stops boats and swimmers.
class_name Ice
extends Node3D

## Width of the pieces that are drawn at once, in meters, and how many of them to each side.
const PIECE := 512.0
const REACH := 12
## Floes nearer than this have sides and ride the waves.
const FINE := 800.0
## No floating ice lies nearer to the equator than this.
const EDGE := 3800.0

var _landscape: Landscape
var _ice: EmbrumeIce
var _shapes: Array
var _floes := ShaderMaterial.new()
var _bergs := ShaderMaterial.new()
## Pieces by their number round the world: the north from 0 on, the south from `_count` on.
var _pieces := {}
var _count := 0


func setup(landscape: Landscape) -> void:
	_landscape = landscape
	_ice = EmbrumeIce.of(landscape.world)
	_shapes = EmbrumeIce.shapes()
	_count = roundi(landscape.world.size().x / PIECE)
	for material: ShaderMaterial in [_floes, _bergs]:
		material.shader = load("res://shaders/ice.gdshader")
		material.set_shader_parameter("floes", material == _floes)
		material.set_shader_parameter("canopy_map", landscape.water_material.get_shader_parameter("canopy_map"))


## Draws the ice about the eye, at most one new piece a frame, the nearest first.
func follow(eye: Vector3, time: float) -> void:
	var wanted := {}
	if absf(eye.z) > EDGE - 3000.0:
		_floes.set_shader_parameter("waves", _landscape.sea.waves(time))
		var middle := floori(eye.x / PIECE)
		for step in 2 * REACH + 1:
			var k := middle + (step + 1) / 2 * (1 if step % 2 else -1)
			var key := posmod(k, _count) + (_count if eye.z > 0.0 else 0)
			var fine := absf((k + 0.5) * PIECE - eye.x) < FINE and absf(eye.z) > EDGE
			wanted[key] = true
			if not _pieces.has(key) or _pieces[key].get_meta("fine") != fine:
				if wanted.has(-1):
					continue
				wanted[-1] = true
				_drop(key)
				_pieces[key] = _piece(posmod(k, _count) * PIECE, eye.z > 0.0, fine)
				add_child(_pieces[key])
			_pieces[key].position.x = k * PIECE
	for key: int in _pieces.keys():
		if not wanted.has(key):
			_drop(key)


## Whether all that is in reach is drawn.
func settled(eye: Vector3) -> bool:
	return absf(eye.z) <= EDGE - 3000.0 or _pieces.size() >= 2 * REACH + 1


func _drop(key: int) -> void:
	if _pieces.has(key):
		_pieces[key].queue_free()
		_pieces.erase(key)


func _piece(x: float, south: bool, fine: bool) -> Node3D:
	x = _landscape.world.wrap(x)
	var out := Node3D.new()
	out.set_meta("fine", fine)
	var floes := MeshInstance3D.new()
	floes.mesh = _ice.floes(x, PIECE, south, fine)
	floes.material_override = _floes
	floes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	floes.extra_cull_margin = 300.0
	out.add_child(floes)
	var bergs := _ice.bergs(x, PIECE, south)
	for k in range(0, bergs.size(), 2):
		var berg := MeshInstance3D.new()
		berg.mesh = _shapes[int(bergs[k].z)]
		berg.material_override = _bergs
		berg.position = Vector3(bergs[k].x - x, 0, bergs[k].y)
		berg.rotation.y = -bergs[k].w
		berg.scale = Vector3(bergs[k + 1].x, bergs[k + 1].y, bergs[k + 1].x)
		berg.extra_cull_margin = 300.0
		out.add_child(berg)
	return out


## Height of the floe at a place, -INF where there is none.
func top(at: Vector3) -> float:
	if absf(at.z) < EDGE or at.y > 8.0:
		return -INF
	var floe := _ice.floe(at.x, at.z)
	if floe.z == 0.0:
		return -INF
	var time: float = _landscape.sea_time
	return floe.w + _landscape.sea.heave(floe.x, floe.y, _landscape.world.felt_depth(floe.x, floe.y), floe.z, time)


## Where a walker stands who was at the height `from`: beside the icebergs and the cliff, and on
## the floes, which a swimmer climbs within half a second. `at` holds the height of the ground.
func stand(at: Vector3, from: float, delta: float) -> Vector3:
	if absf(at.z) < EDGE or from > 8.0:
		return at
	var hit := _ice.touch(at.x, at.z, 0.4, false)
	at += Vector3(hit.x, 0, hit.z) * hit.y
	var floe := top(Vector3(at.x, from, at.z))
	if floe > at.y:
		at.y = minf(floe, maxf(from, at.y) + 4.0 * delta) if from < floe - 0.3 else floe
	return at


## Pushes a hull out of the ice at its bow, its middle and its stern, and holds it back.
func stop(boat: Boat) -> void:
	if absf(boat.global_position.z) < EDGE:
		return
	var kind: Dictionary = Boat.KINDS[boat.kind]
	for share: float in [-0.42, 0.0, 0.42]:
		var arm: Vector3 = boat.global_basis * Vector3(0, 0, share * kind.length)
		var at := boat.global_position + arm
		var hit := _ice.touch(at.x, at.z, kind.beam * (0.5 if share == 0.0 else 0.3), true)
		if hit.y <= 0.0:
			continue
		var out := Vector3(hit.x, 0, hit.z)
		var speed := (boat.linear_velocity + boat.angular_velocity.cross(arm)).dot(out)
		boat.apply_force(out * boat.mass * maxf(minf(hit.y, 1.0) * 30.0 - speed * 4.0, 0.0), arm)
