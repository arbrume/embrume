## Buildings: pieces snapped to a grid that each first floor starts. A piece stands on the ground
## or hangs on its neighbours, which hold it less and less far from the ground.
class_name Building
extends Node3D

signal said(text: String)

## Share of its strength that a piece loses to the one it holds up, above it or beside it.
const LOSS_UP := 0.08
const LOSS_ASIDE := 0.24
## Longest leg under a floor, in meters.
const LEG := 2.6
const REACH := 5.5

var landscape: Landscape
var woods: Woodcutting
## Frame, its inverse, and the pieces by their first slot; `slots` maps every slot to that name,
## `joined` every point of the lattice to the names of the pieces that touch it.
var houses: Array[Dictionary] = []
## Counts what was added and taken away.
var changes := 0

var _meshes := {}
var _near: Array[Dictionary] = []
var _near_at := Vector3.INF


func setup(land: Landscape, cutting: Woodcutting) -> void:
	landscape = land
	woods = cutting


func mesh(kind: String) -> ArrayMesh:
	if not _meshes.has(kind):
		_meshes[kind] = Pieces.mesh(kind, landscape)
	return _meshes[kind]


## Every piece within some meters of the last place asked for, for the many questions of a frame.
func near(at: Vector3) -> Array[Dictionary]:
	if at.distance_squared_to(_near_at) > 9.0:
		_near_at = at
		_near.clear()
		for house in houses:
			for name: String in house.pieces:
				var piece: Dictionary = house.pieces[name]
				if piece.at.origin.distance_squared_to(at) < 196.0:
					_near.append(piece)
	return _near


## Where a piece may go for one who looks along `forward`: the house, the cell, the turn, the frame,
## and what is in the way (`problem`, empty when nothing is).
func plan(kind: String, eye: Vector3, forward: Vector3, turn: int) -> Dictionary:
	var best := {}
	var score := 1.15
	for h in houses.size():
		var house := houses[h]
		if house.pieces.is_empty():
			continue
		var from: Vector3 = house.inverse * eye
		var way: Vector3 = house.inverse.basis * forward
		if not _reaches(house, eye):
			continue
		var facing := _facing(house, forward)
		var seen := {}
		var t := 0.8
		while t < REACH:
			var p := from + way * t
			t += 0.35
			var ground: Vector3 = house.frame * p
			if ground.y < landscape.world.height(ground.x, ground.z) - 0.5:
				break
			for c: Array in _candidates(kind, p, (turn + facing) % 4):
				var key := str(c)
				if seen.has(key):
					continue
				seen[key] = true
				var middle := Pieces.frame(kind, c[0], c[1]) * Pieces.middle(kind)
				var along := maxf((middle - from).dot(way), 0.0)
				var off := (from + way * along).distance_to(middle) + along * 0.06
				# A piece that joins others goes before one that stands by itself.
				if not _joins(house, kind, c[0], c[1]):
					off += 0.5
				if off >= score or not _free(house, kind, c[0], c[1]):
					continue
				var strength := _strength(house, kind, c[0], c[1])
				if strength <= 0.0:
					continue
				score = off
				best = {house = h, cell = c[0], turn = c[1], at = house.frame * Pieces.frame(kind, c[0], c[1]), problem = ""}
	if best.is_empty():
		if kind != "floor":
			return {problem = "a building starts with a floor" if houses.is_empty() else "look at a building it can join"}
		best = _start(eye, forward, turn)
	if best.has("at") and best.problem == "":
		best.problem = _obstacle(kind, best.at)
	return best


## A quarter turn that has a piece face away from the builder.
func _facing(house: Dictionary, forward: Vector3) -> int:
	var way: Vector3 = house.inverse.basis * forward
	return posmod(roundi(atan2(-way.x, -way.z) / (PI * 0.5)), 4)


func _reaches(house: Dictionary, eye: Vector3) -> bool:
	return house.pieces.values().any(func(p: Dictionary) -> bool: return p.at.origin.distance_squared_to(eye) < 81.0)


## Cells and turns that a point of a line of sight tells of.
func _candidates(kind: String, p: Vector3, turn: int) -> Array:
	var on: String = Pieces.ALL[kind].on
	var half: float = Pieces.ALL[kind].units * 0.5
	var cell := Vector3i(roundi(p.x / Pieces.CELL), roundi(p.y / Pieces.STEP - half), roundi(p.z / Pieces.CELL))
	if on != "edge":
		return [[cell, turn if on != "floor" else 0]]
	var local := p - Vector3(cell) * Vector3(Pieces.CELL, 0, Pieces.CELL)
	var out := []
	# The edge along X or along Z that is the closest to the point.
	out.append([cell + (Vector3i(0, 0, 1) if local.z > 0.0 else Vector3i.ZERO), 0 if turn % 4 < 2 else 2])
	out.append([cell + (Vector3i(1, 0, 0) if local.x > 0.0 else Vector3i.ZERO), 1 if turn % 4 < 2 else 3])
	return out


func _free(house: Dictionary, kind: String, cell: Vector3i, turn: int) -> bool:
	return not Pieces.slots(kind, cell, turn).any(func(s: String) -> bool: return house.slots.has(s))


func _joins(house: Dictionary, kind: String, cell: Vector3i, turn: int) -> bool:
	var shared := 0
	for j in Pieces.joints(kind, cell, turn):
		shared += int(not house.joined.get(j, []).is_empty())
	return shared >= 2


## How firmly a piece would stand: 1 on the ground, less on what holds it, 0 in the air.
func _strength(house: Dictionary, kind: String, cell: Vector3i, turn: int, but := "") -> float:
	if _grounded(house, kind, cell, turn):
		return 1.0
	var shared := {}
	for j in Pieces.joints(kind, cell, turn):
		for name: String in house.joined.get(j, []):
			shared[name] = shared.get(name, 0) + 1
	var best := 0.0
	for name: String in shared:
		if name != but and shared[name] >= 2:
			var other: Dictionary = house.pieces[name]
			var above: bool = Pieces.ALL[other.kind].on == "edge" and other.cell.y < cell.y or Pieces.ALL[kind].on == "edge"
			best = maxf(best, other.strength - (LOSS_UP if above else LOSS_ASIDE))
	return best


func _grounded(house: Dictionary, kind: String, cell: Vector3i, turn: int) -> bool:
	var on: String = Pieces.ALL[kind].on
	if on == "roof" or kind == "gable":
		return false
	var most := LEG if on == "floor" else 0.4
	for j in Pieces.joints(kind, cell, turn):
		if j.y == cell.y:
			var at: Vector3 = house.frame * _corner(j)
			if at.y - landscape.world.height(at.x, at.z) > most:
				return false
	return true


static func _corner(joint: Vector3i) -> Vector3:
	return Vector3(joint.x - 0.5, 0, joint.z - 0.5) * Pieces.CELL + Vector3(0, joint.y * Pieces.STEP, 0)


## A first floor on the ground one looks at.
func _start(eye: Vector3, forward: Vector3, turn: int) -> Dictionary:
	var at := eye
	for k in 28:
		at = eye + forward * (1.2 + k * 0.16)
		if at.y < landscape.world.height(at.x, at.z):
			break
	var frame := Transform3D(Basis(Vector3.UP, atan2(-forward.x, -forward.z) + turn * PI / 12.0), at)
	var low := INF
	var high := -INF
	for i in 3:
		for j in 3:
			var p := frame * Vector3(i - 1.0, 0, j - 1.0)
			var y := landscape.world.height(p.x, p.z)
			low = minf(low, y)
			high = maxf(high, y)
	frame.origin.y = high + 0.14
	var out := {house = -1, cell = Vector3i.ZERO, turn = 0, at = frame, problem = ""}
	if frame.origin.y - low > LEG:
		out.problem = "too steep here"
	elif low < -1.6:
		out.problem = "the water is too deep"
	return out


## What stands where a piece would go.
func _obstacle(kind: String, at: Transform3D) -> String:
	for t in landscape.world.trees_near(at.origin.x, at.origin.z, 2.4):
		var p := at.affine_inverse() * Vector3(t.x, at.origin.y, t.y)
		var room := woods.diameter(int(t.w), t.z) * 0.5
		var deep := 1.0 if Pieces.ALL[kind].on != "edge" else 0.1
		if t.z > 2.0 and absf(p.x) < 1.0 + room and absf(p.z) < deep + room:
			return "a tree is in the way"
	if kind == "floor":
		for k in 5:
			var p := at * Vector3([0.0, -0.8, 0.8, 0.8, -0.8][k], 0, [0.0, -0.8, -0.8, 0.8, 0.8][k])
			if landscape.world.height(p.x, p.z) > at.origin.y + 0.02:
				return "the ground is too high here"
	return ""


## Puts a piece where a plan says, and returns it.
func place(kind: String, plan_of: Dictionary) -> Dictionary:
	var house: Dictionary
	if plan_of.house < 0:
		house = {frame = plan_of.at, inverse = plan_of.at.affine_inverse(), pieces = {}, slots = {}, joined = {}}
		houses.append(house)
	else:
		house = houses[plan_of.house]
	var piece := _add(house, kind, plan_of.cell, plan_of.turn)
	_settle(house)
	return piece


func _add(house: Dictionary, kind: String, cell: Vector3i, turn: int) -> Dictionary:
	var slots := Pieces.slots(kind, cell, turn)
	var at: Transform3D = house.frame * Pieces.frame(kind, cell, turn)
	var node := MeshInstance3D.new()
	node.mesh = mesh(kind)
	add_child(node)
	node.global_transform = at
	var piece := {
		kind = kind, cell = cell, turn = turn, at = at, inverse = at.affine_inverse(), node = node, open = false,
		joints = Pieces.joints(kind, cell, turn), strength = _strength(house, kind, cell, turn), house = house, name = slots[0],
		wear = 0.0, bearing = {},
		boxes = Pieces.boxes(kind).map(func(b: Array) -> Array: return [(at * b[0]).affine_inverse(), b[1]]),
	}
	if kind == "doorway":
		piece.door = MeshInstance3D.new()
		piece.door.mesh = mesh("door")
		node.add_child(piece.door)
		piece.door.position = Vector3(-0.51, 0, 0)
	elif kind == "floor" and _grounded(house, kind, cell, turn):
		_legs(node, at)
	house.pieces[slots[0]] = piece
	for s in slots:
		house.slots[s] = slots[0]
	for j: Vector3i in piece.joints:
		house.joined.get_or_add(j, []).append(slots[0])
	_near_at = Vector3.INF
	changes += 1
	return piece


## Posts from the corners of a floor into the ground.
func _legs(node: Node3D, at: Transform3D) -> void:
	for x: float in [-0.92, 0.92]:
		for z: float in [-0.92, 0.92]:
			var top := at * Vector3(x, -0.12, z)
			var long := top.y - landscape.world.height(top.x, top.z) + 0.3
			if long > 0.35:
				var leg := MeshInstance3D.new()
				leg.mesh = Shapes.log_mesh(long, 0.09, 0.95, landscape.bark_material(Pieces.OAK), landscape.wood_material("cut"))
				node.add_child(leg)
				leg.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(x, -0.12 - long * 0.5, z))


## Works out again what holds what; returns the pieces that nothing holds up any more.
func _settle(house: Dictionary) -> Array[Dictionary]:
	for piece: Dictionary in house.pieces.values():
		piece.bearing = {}
		piece.strength = 1.0 if _grounded(house, piece.kind, piece.cell, piece.turn) else 0.0
	for pass_of in 24:
		var changed := false
		for piece: Dictionary in house.pieces.values():
			var now := _strength(house, piece.kind, piece.cell, piece.turn, piece.name)
			if now > piece.strength + 0.001:
				piece.strength = now
				changed = true
		if not changed:
			break
	var loose: Array[Dictionary] = []
	loose.assign(house.pieces.values().filter(func(p: Dictionary) -> bool: return p.strength <= 0.0))
	return loose


## How a piece bears the wind: the load it can `hold` (`Wear`), whether it lies `low` on the ground,
## and whether the wind gets under it (`open`), as under a roof on bare frames.
func bearing(piece: Dictionary) -> Dictionary:
	if piece.bearing.is_empty():
		var shared := {}
		for j: Vector3i in piece.joints:
			for name: String in piece.house.joined.get(j, []):
				shared[name] = shared.get(name, 0) + 1
		shared.erase(piece.name)
		var others := shared.keys().filter(func(n: String) -> bool: return shared[n] >= 2)
		var open: bool = piece.kind == "roof" and others.any(func(n: String) -> bool: return piece.house.pieces[n].kind == "frame")
		piece.bearing = {hold = Wear.hold(piece.kind, piece.strength, others.size()), low = piece.strength >= 1.0, open = open}
	return piece.bearing


## Marks a piece as worn by storms, from 0 to 1, and shows it: it sags and splinters, and thatch
## loses its straw.
func set_wear(piece: Dictionary, worn: float) -> void:
	piece.wear = clampf(worn, 0.0, 1.0)
	var node: MeshInstance3D = piece.node
	var lot := hash(piece.name)
	var way := Vector3(sin(lot), 0.0, cos(lot)) if piece.kind == "roof" or piece.kind == "floor" else Vector3(0.6 * sin(lot), 0.15, 1.0)
	node.transform = piece.at * Transform3D(Basis(way.normalized(), 0.13 * piece.wear * (1.0 if lot % 2 == 0 else -1.0)), Vector3(0, -0.07 * piece.wear, 0))
	node.set_instance_shader_parameter("wear", piece.wear)
	if piece.wear < 0.3:
		if node.has_node("broken"):
			node.get_node("broken").free()
	elif not node.has_node("broken"):
		var broken := MeshInstance3D.new()
		broken.name = "broken"
		broken.mesh = mesh("broken")
		node.add_child(broken)
		var up := Vector3(0, Pieces.STEP * 0.5 + 0.1, 0) if piece.kind == "roof" else Vector3(0, 0.02, 0) if piece.kind == "floor" else Pieces.middle(piece.kind)
		broken.transform = Transform3D(Basis(Vector3.RIGHT, atan2(Pieces.STEP, Pieces.CELL) - PI * 0.5 if piece.kind == "roof" else -PI * 0.5 if piece.kind == "floor" else 0.0), up)


## Lets the node of a piece fall to the ground, where it lies for a while.
func _tumble(piece: Dictionary) -> void:
	var node: MeshInstance3D = piece.node
	var to := node.global_position + Vector3(randf_range(-1.6, 1.6), 0, randf_range(-1.6, 1.6))
	to.y = landscape.world.height(to.x, to.z) + 0.12
	var turn := Basis.from_euler(Vector3(PI * 0.5 + randf_range(-0.15, 0.15), node.global_rotation.y + randf_range(-0.5, 0.5), 0))
	var tween := create_tween()
	tween.tween_property(node, "global_transform", Transform3D(turn, to), 0.4 + 0.25 * sqrt(maxf(node.global_position.y - to.y, 0.0))).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_interval(40.0)
	tween.tween_callback(node.queue_free)


## Takes a piece down, with all that only it held up; returns the kinds that came down. Those that a
## storm takes are seen `falling`.
func remove(piece: Dictionary, falling := false) -> Array[String]:
	var house: Dictionary = piece.house
	var gone: Array[String] = []
	var next: Array[Dictionary] = [piece]
	while not next.is_empty():
		for p in next:
			gone.append(p.kind)
			if falling:
				_tumble(p)
			else:
				p.node.queue_free()
			house.pieces.erase(p.name)
			for s: String in house.slots.keys():
				if house.slots[s] == p.name:
					house.slots.erase(s)
			for j: Vector3i in p.joints:
				house.joined[j].erase(p.name)
		next = _settle(house)
	_near_at = Vector3.INF
	changes += 1
	if house.pieces.is_empty():
		houses.erase(house)
	return gone


## The piece one looks at, within reach, and how far it is.
func aimed(eye: Vector3, forward: Vector3, reach := 4.0) -> Dictionary:
	var best := {}
	var share := 1.0
	for piece in near(eye):
		var s := _hit(piece, eye, eye + forward * reach)
		if s < share:
			share = s
			best = piece
	return best


func turn_door(piece: Dictionary) -> void:
	piece.open = not piece.open
	var tween := create_tween()
	tween.tween_property(piece.door, "rotation:y", -1.75 if piece.open else 0.0, 0.35).set_trans(Tween.TRANS_SINE)


## Boxes of a piece that are in the way now: an open door is not.
static func _solid(piece: Dictionary) -> Array:
	return piece.boxes.slice(0, -1) if piece.open else piece.boxes


## Share of the way between two places where it meets a piece, 1 when it does not.
static func _hit(piece: Dictionary, from: Vector3, to: Vector3) -> float:
	var best := 1.0
	for box: Array in _solid(piece):
		var a: Vector3 = box[0] * from
		var d: Vector3 = box[0].basis * (to - from)
		var enter := 0.0
		var leave := 1.0
		for axis in 3:
			if absf(d[axis]) < 0.00001:
				if absf(a[axis]) > box[1][axis]:
					leave = -1.0
				continue
			var s: float = (-box[1][axis] * signf(d[axis]) - a[axis]) / d[axis]
			var e: float = (box[1][axis] * signf(d[axis]) - a[axis]) / d[axis]
			enter = maxf(enter, s)
			leave = minf(leave, e)
		if enter < leave and enter < best:
			best = enter
	return best


## Share of the way between two places that is free of walls, floors and roofs.
func free_way(from: Vector3, to: Vector3) -> float:
	var free := 1.0
	for piece in near(from):
		free = minf(free, _hit(piece, from, to))
	return free if free >= 1.0 else maxf(free - 0.2 / maxf(from.distance_to(to), 0.2), 0.0)


## Height that feet at a place rest on: that of a floor or of stairs over `ground`, if any.
func stand(at: Vector3, ground: float) -> float:
	for piece in near(at):
		if Pieces.ALL[piece.kind].on != "edge":
			var local: Vector3 = piece.inverse * at
			var y: float = piece.at.origin.y + Pieces.top(piece.kind, local)
			if y > ground and y < at.y + 0.65:
				ground = y
	return ground


## The same for a single foot of a walker, which rests on the treads of the stairs.
func foothold(at: Vector3, ground: float) -> float:
	for piece in near(at):
		if Pieces.ALL[piece.kind].on != "edge":
			var y: float = piece.at.origin.y + Pieces.tread(piece.kind, piece.inverse * at)
			if y > ground and y < at.y + 0.65:
				ground = y
	return ground


func on_stairs(at: Vector3) -> bool:
	for piece in near(at):
		if piece.kind == "stairs" and absf(piece.at.origin.y + Pieces.top("stairs", piece.inverse * at) - at.y) < 0.1:
			return true
	return false


## Whether feet at a place rest on a floor, stairs or a roof.
func under(at: Vector3) -> bool:
	return stand(at, -INF) > at.y - 0.1


## Keeps a walker out of the walls, and their head out of the floor above.
func push_out(at: Vector3, radius := 0.27) -> Vector3:
	for piece in near(at):
		if Pieces.ALL[piece.kind].on != "edge":
			continue
		for box: Array in _solid(piece):
			var p: Vector3 = box[0] * (at + Vector3(0, 1.0, 0))
			var half: Vector3 = box[1]
			# From the knees to the top of the head: low sills are stepped over.
			if absf(p.y) > half.y + 0.65:
				continue
			var held := Vector3(clampf(p.x, -half.x, half.x), p.y, clampf(p.z, -half.z, half.z))
			var off := p - held
			if off.length_squared() >= radius * radius:
				continue
			var out: Vector3
			if off.length_squared() > 0.000001:
				out = held + off.normalized() * radius
			else:
				out = Vector3(p.x, p.y, signf(p.z + 0.0001) * (half.z + radius))
			at += box[0].basis.inverse() * (out - p)
	return at


## Height of the lowest floor over a head at a place.
func ceiling(at: Vector3) -> float:
	var low := INF
	for piece in near(at):
		if piece.kind == "floor":
			var local: Vector3 = piece.inverse * at
			if maxf(absf(local.x), absf(local.z)) < Pieces.CELL * 0.5 and piece.at.origin.y > at.y + 1.0:
				low = minf(low, piece.at.origin.y - 0.2)
	return low


## What keeps the weather off a place: a roof or not, and the share of the wind that walls stop.
func cover(at: Vector3) -> Dictionary:
	if near(at).is_empty():
		return {roof = false, walls = 0.0}
	var chest := at + Vector3(0, 1.1, 0)
	var walls := 0
	for k in 12:
		var way := Vector3(sin(k * TAU / 12), 0, cos(k * TAU / 12)) * 7.0
		walls += int(near(at).any(func(p: Dictionary) -> bool: return _hit(p, chest, chest + way) < 1.0))
	return {roof = near(at).any(func(p: Dictionary) -> bool: return _hit(p, chest, chest + Vector3(0.01, 9.0, 0.02)) < 1.0), walls = walls / 12.0}


## Puts up a whole house: `[kind, x, y, z, turn]` of each piece, in an order in which each one holds.
func raise(plan: Array, frame: Transform3D) -> Dictionary:
	for k in plan.size():
		var p: Array = plan[k]
		place(p[0], {house = -1 if k == 0 else houses.size() - 1, cell = Vector3i(p[1], p[2], p[3]), turn = p[4], at = frame})
	return houses[-1]


## The buildings as plain values, and back.
func written() -> Array:
	return houses.map(func(h: Dictionary) -> Dictionary:
		var f: Transform3D = h.frame
		return {at = [f.origin.x, f.origin.y, f.origin.z], yaw = f.basis.get_euler().y, pieces = h.pieces.values().map(
			func(p: Dictionary) -> Array: return [p.kind, p.cell.x, p.cell.y, p.cell.z, p.turn, int(p.open), snappedf(p.wear, 0.01)])})


func restore(saved: Array) -> void:
	for h: Dictionary in saved:
		var frame := Transform3D(Basis(Vector3.UP, h.yaw), Vector3(h.at[0], h.at[1], h.at[2]))
		var house := {frame = frame, inverse = frame.affine_inverse(), pieces = {}, slots = {}, joined = {}}
		houses.append(house)
		for p: Array in h.pieces:
			if Pieces.ALL.has(p[0]):
				var piece := _add(house, p[0], Vector3i(int(p[1]), int(p[2]), int(p[3])), int(p[4]))
				if int(p[5]) == 1:
					turn_door(piece)
				if p.size() > 6 and p[6] > 0.0:
					set_wear(piece, p[6])
		_settle(house)
