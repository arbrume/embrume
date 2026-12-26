## Felling: blows on standing trees, their fall, and the trunks they leave.
class_name Woodcutting
extends Node3D

signal fell_down(at: Vector3, mass: float)

## Share of the height of a tree that is left as a trunk.
const LIMBED := 0.62

var landscape: Landscape
var felled := PackedInt64Array()
## Trunks on the ground: species, volume, diameter, length, node, and the ends `a` and `b`.
var trunks: Array[Dictionary] = []

var _wounds := {}
var _falling: Array[Dictionary] = []


func setup(land: Landscape) -> void:
	landscape = land


## The standing tree in front of the player: x, z, height and id, or null.
func aimed(eye: Vector3, forward: Vector3) -> Variant:
	var best: Variant = null
	var near := 3.0
	for t in landscape.world.trees_near(eye.x, eye.z, 3.6):
		var to := Vector2(t.x - eye.x, t.y - eye.z)
		var away := to.length() - diameter(int(t.w), t.z) * 0.5
		if away < near and to.normalized().dot(Vector2(forward.x, forward.z).normalized()) > 0.85:
			near = away
			best = t
	return best


## Diameter at breast height, as the world generator has it (`Plant::diameter`).
func diameter(id: int, height: float) -> float:
	var s := landscape.world.species(landscape.world.tree_species(id))
	var t := clampf(height / s.height, 0.0, 1.0)
	return s.dbh * (0.55 * t + 0.45 * pow(t, 4.0))


## One blow of the axe, `force` times that of flint; returns the share of the trunk cut through.
func strike(tree: Vector4, from: Vector3, force := 1.0) -> float:
	var id := int(tree.w)
	var species := landscape.world.tree_species(id)
	var wood := landscape.world.species(species)
	var d := diameter(id, tree.z)
	# A blow takes a chip; the work grows with the section and with the density of the wood.
	var blows := maxf(3.0, 170.0 * d * d * wood.green / 900.0)
	blows = minf(blows, 60.0)
	_wounds[id] = _wounds.get(id, 0.0) + force / blows
	if _wounds[id] >= 1.0:
		_wounds.erase(id)
		_topple(id, species, tree, d, from)
		return 1.0
	return _wounds[id]


func _topple(id: int, species: int, tree: Vector4, d: float, from: Vector3) -> void:
	var look: Dictionary = landscape.forest.look(id)
	var foot := Vector3(tree.x, landscape.world.height(tree.x, tree.y), tree.y)
	landscape.forest.fell(id)
	felled.append(id)
	var pivot := Node3D.new()
	add_child(pivot)
	pivot.global_position = foot
	var body := MeshInstance3D.new()
	body.mesh = look.mesh
	body.scale = Vector3.ONE * look.scale
	body.rotation.y = look.yaw
	pivot.add_child(body)
	# It falls away from the cut, drawn a little downhill.
	var away := (foot - from) * Vector3(1, 0, 1)
	var down := landscape.world.normal(foot.x, foot.z) * Vector3(1, 0, 1)
	var way := (away.normalized() + down * 1.5).normalized()
	_falling.append({
		pivot = pivot, axis = Vector3.UP.cross(way).normalized(), way = way, angle = 0.02, speed = 0.02,
		height = tree.z, species = species, diameter = d, id = id, rest = 0.0,
	})


func _process(delta: float) -> void:
	for f in _falling.duplicate():
		if f.rest > 0.0:
			f.rest += delta
			if f.rest > 4.0:
				_falling.erase(f)
				f.pivot.queue_free()
				var foot: Vector3 = f.pivot.global_position
				lay(f.species, f.diameter, f.height, foot, f.way)
			continue
		# A rod that turns about its foot, slowed by the air in its crown.
		f.speed += (1.5 * 9.81 / f.height * sin(f.angle) - 0.35 * f.speed * absf(f.speed)) * delta
		f.angle += f.speed * delta
		f.pivot.basis = Basis(f.axis, f.angle)
		var tip: Vector3 = f.pivot.global_position + (Vector3.UP * cos(f.angle) + f.way * sin(f.angle)) * f.height * 0.7
		if tip.y < maxf(landscape.world.height(tip.x, tip.z), 0.0) + 0.6 or f.angle > 2.4:
			f.rest = 0.01
			fell_down.emit(tip, 400.0 * f.diameter * f.diameter * f.height)


## Volume of the trunk of a tree, in cubic meters.
static func volume(d: float, height: float) -> float:
	return PI * d * d * 0.25 * height * LIMBED * 0.68


## The trunks on the ground, and those of the trees still falling.
func timber() -> Array[Dictionary]:
	var out := trunks.duplicate()
	for f in _falling:
		out.append(f.merged({foot = f.pivot.global_position, volume = volume(f.diameter, f.height)}))
	return out


## Leaves a limbed trunk on the ground.
func lay(species: int, d: float, height: float, foot: Vector3, way: Vector3) -> void:
	var length := height * LIMBED
	var node := MeshInstance3D.new()
	node.mesh = Shapes.log_mesh(length, d * 0.5, 0.62, landscape.bark_material(species), landscape.wood_material("cut"))
	add_child(node)
	var a := foot + way * 0.6
	var b := foot + way * (0.6 + length)
	a.y = landscape.world.height(a.x, a.z) + d * 0.42
	b.y = landscape.world.height(b.x, b.z) + d * 0.3
	node.look_at_from_position((a + b) * 0.5, a, Vector3.UP)
	trunks.append({
		species = species, diameter = d, height = height, foot = foot, way = way,
		volume = volume(d, height), node = node, a = a, b = b,
	})


## Whether a place is in a trunk on the ground, or within `margin` meters of one.
func in_trunk(at: Vector3, margin: float) -> bool:
	return trunks.any(func(t: Dictionary) -> bool:
		return Geometry3D.get_closest_point_to_segment(at, t.a, t.b).distance_to(at) < t.diameter * 0.5 + margin)


## Trunks within hauling distance, the largest first.
func near(at: Vector3, reach := 45.0) -> Array[Dictionary]:
	var out := trunks.filter(func(t: Dictionary) -> bool: return t.node.global_position.distance_to(at) < reach)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.volume > b.volume)
	return out


## Uses up `volume` cubic meters of the given trunks; returns the species most used.
func consume(from: Array[Dictionary], volume: float) -> int:
	var used := {}
	for t in from:
		if volume <= 0.0:
			break
		var share := minf(t.volume, volume)
		used[t.species] = used.get(t.species, 0.0) + share
		volume -= share
		t.volume -= share
		if t.volume < 0.05:
			t.node.queue_free()
			trunks.erase(t)
	var best := 0
	for s: int in used:
		if used[s] > used.get(best, 0.0) or not used.has(best):
			best = s
	return best
