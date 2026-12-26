## The pieces that buildings are made of, on a grid of 2 m cells with half floors of 1.2 m.
##
## A piece stands in a cell (`floor`, `roof`, `stair`) or on an edge between two (`edge`). In its
## own frame it is centred on its slot, its foot at y = 0; edges run along X, roofs and stairs
## climb towards -Z.
class_name Pieces

const CELL := 2.0
const STEP := 1.2

## `on` is the slot, `units` the half floors it takes up, `timber` cubic meters of trunks nearby.
const ALL := {
	"floor": {name = "Floor", on = "floor", units = 0, needs = {}, timber = 0.10},
	"wall": {name = "Log wall", on = "edge", units = 2, needs = {}, timber = 0.16},
	"wattle": {name = "Wattle wall", on = "edge", units = 2, needs = {"stick": 10, "fibre": 4}},
	"doorway": {name = "Door", on = "edge", units = 2, needs = {"rope": 1}, timber = 0.14},
	"window": {name = "Wall with a window", on = "edge", units = 2, needs = {}, timber = 0.14},
	"rail": {name = "Low wall", on = "edge", units = 1, needs = {}, timber = 0.08},
	"frame": {name = "Open frame", on = "edge", units = 2, needs = {}, timber = 0.06},
	"roof": {name = "Thatched roof", on = "roof", units = 1, needs = {"fibre": 6, "stick": 4}, timber = 0.04},
	"gable": {name = "Gable", on = "edge", units = 1, needs = {}, timber = 0.05},
	"stairs": {name = "Stairs", on = "stair", units = 2, needs = {}, timber = 0.10},
}


## Middle of a piece over its foot, where one looks to place it.
static func middle(kind: String) -> Vector3:
	return Vector3(0, ALL[kind].units * STEP * 0.5, 0)


## What stops walkers and sight: a frame and half sides each. The door comes last.
static func boxes(kind: String) -> Array:
	var tall := STEP * 2.0
	var upright := func(x: float, y: float, half: Vector3) -> Array: return [Transform3D(Basis(), Vector3(x, y, 0)), half]
	match kind:
		"floor":
			return [[Transform3D(Basis(), Vector3(0, -0.05, 0)), Vector3(1.0, 0.05, 1.0)]]
		"wall", "wattle":
			return [upright.call(0.0, tall * 0.5, Vector3(1.0, tall * 0.5, 0.09))]
		"doorway":
			return [upright.call(-0.76, tall * 0.5, Vector3(0.24, tall * 0.5, 0.08)), upright.call(0.76, tall * 0.5, Vector3(0.24, tall * 0.5, 0.08)),
				upright.call(0.0, 2.25, Vector3(0.52, 0.15, 0.08)), upright.call(0.0, 1.05, Vector3(0.52, 1.05, 0.05))]
		"window":
			return [upright.call(0.0, 0.5, Vector3(1.0, 0.5, 0.08)), upright.call(0.0, 2.1, Vector3(1.0, 0.3, 0.08)),
				upright.call(-0.7, 1.4, Vector3(0.3, 0.45, 0.08)), upright.call(0.7, 1.4, Vector3(0.3, 0.45, 0.08))]
		"rail":
			return [upright.call(0.0, 0.5, Vector3(1.0, 0.5, 0.08))]
		"frame":
			return [upright.call(-0.94, tall * 0.5, Vector3(0.07, tall * 0.5, 0.07)), upright.call(0.94, tall * 0.5, Vector3(0.07, tall * 0.5, 0.07))]
		"gable":
			return [upright.call(0.5, 0.45, Vector3(0.5, 0.45, 0.06))]
		"roof":
			return [[Transform3D(Basis(Vector3.RIGHT, atan2(STEP, CELL)), Vector3(0, STEP * 0.5 + 0.06, 0)), Vector3(1.0, 0.06, 1.17)]]
	return []


## Points of the lattice that a piece touches, from its cell: joined pieces share two.
static func joints(kind: String, cell: Vector3i, turn: int) -> Array[Vector3i]:
	var p: Dictionary = ALL[kind]
	var out: Array[Vector3i] = []
	if p.on == "edge":
		var along := Vector3i(1, 0, 0) if turn % 2 == 0 else Vector3i(0, 0, 1)
		out = [cell, cell + along]
		if kind == "gable":
			out.append(cell + Vector3i.UP + (along if turn < 2 else Vector3i.ZERO))
		else:
			out.append_array([cell + Vector3i.UP * p.units, cell + along + Vector3i.UP * p.units])
		return out
	var corners: Array[Vector3i] = [cell, cell + Vector3i(1, 0, 0), cell + Vector3i(1, 0, 1), cell + Vector3i(0, 0, 1)]
	if p.on == "floor":
		return corners
	# The low side is the one a walker climbs from: south, unless turned.
	var low: Array = [[3, 2], [2, 1], [1, 0], [0, 3]][turn]
	for k in 4:
		out.append(corners[k] + (Vector3i.ZERO if k in low else Vector3i.UP * int(p.units)))
	return out


## The places of the grid that a piece fills.
static func slots(kind: String, cell: Vector3i, turn: int) -> Array[String]:
	var p: Dictionary = ALL[kind]
	var out: Array[String] = []
	for u in maxi(p.units, 1):
		var side := "%d" % (turn % 2) if p.on == "edge" else ""
		out.append("%s%s %d %d %d" % [p.on, side, cell.x, cell.y + u, cell.z])
	return out


## Frame of a piece in that of its building.
static func frame(kind: String, cell: Vector3i, turn: int) -> Transform3D:
	var corner := Vector3(cell) * Vector3(CELL, STEP, CELL) - Vector3(CELL, 0, CELL) * 0.5
	if ALL[kind].on == "edge":
		var along := Vector3(CELL * 0.5, 0, 0) if turn % 2 == 0 else Vector3(0, 0, CELL * 0.5)
		return Transform3D(Basis(Vector3.UP, [0.0, -PI * 0.5, PI, PI * 0.5][turn]), corner + along)
	return Transform3D(Basis(Vector3.UP, turn * PI * 0.5), corner + Vector3(CELL, 0, CELL) * 0.5)


## Height of what one walks on over a point of a piece, in its own frame; -INF beside it.
static func top(kind: String, at: Vector3) -> float:
	if maxf(absf(at.x), absf(at.z)) > CELL * 0.5 + 0.03:
		return -INF
	match kind:
		"floor":
			return 0.0
		"stairs":
			return clampf(0.5 - at.z / CELL, 0.0, 1.0) * STEP * 2.0
		"roof":
			return (0.5 - at.z / CELL) * STEP + 0.12
	return -INF


## The same for a foot, which rests on the single treads of the stairs.
static func tread(kind: String, at: Vector3) -> float:
	var y := top(kind, at)
	if kind != "stairs" or y == -INF:
		return y
	return (clampf(floorf(y / (STEP * 0.2)), 0.0, 9.0) + 0.5) * STEP * 0.2 + 0.105


static func mesh(kind: String, land: Landscape) -> ArrayMesh:
	var kit := Kit.new()
	var cut := land.wood_material("cut")
	var planks := land.wood_material("planks")
	var bark := land.bark_material(OAK)
	var tall := STEP * 2.0
	match kind:
		"floor":
			for k in 8:
				kit.board(Vector3(-0.875 + k * 0.25, -0.025, -1.0), Vector3(-0.875 + k * 0.25, -0.025, 1.0), Vector2(0.24, 0.05), Vector3.UP, planks)
			for z: float in [-0.93, 0.0, 0.93]:
				kit.pole(Vector3(-1.0, -0.12, z), Vector3(1.0, -0.12, z), 0.07, bark, cut)
		"wall":
			_logs(kit, 0.0, tall, -1.05, 1.05, bark, cut)
		"wattle":
			for k in 6:
				kit.pole(Vector3(-0.95 + k * 0.38, 0, 0), Vector3(-0.95 + k * 0.38, tall, 0), 0.035, cut)
			# Rods pass before and behind the stakes in turn.
			for j in 34:
				var y := 0.05 + j * 0.069
				for k in 5:
					var side := 0.04 if (j + k) % 2 == 0 else -0.04
					kit.pole(Vector3(-0.97 + k * 0.38, y, side), Vector3(-0.55 + k * 0.38, y, -side), 0.022, bark, cut, 1.0)
		"doorway":
			_logs(kit, 0.0, tall, -1.05, -0.56, bark, cut)
			_logs(kit, 0.0, tall, 0.56, 1.05, bark, cut)
			_logs(kit, 2.1, tall, -0.6, 0.6, bark, cut)
			for x: float in [-0.55, 0.55]:
				kit.board(Vector3(x, 0, 0), Vector3(x, 2.12, 0), Vector2(0.2, 0.07), Vector3.RIGHT, planks)
		"door":
			# Hung on its edge at x = 0.
			for k in 4:
				kit.board(Vector3(0.13 + k * 0.255, 0.02, 0), Vector3(0.13 + k * 0.255, 2.08, 0), Vector2(0.25, 0.045), Vector3.BACK, planks)
			for y: float in [0.35, 1.7]:
				kit.board(Vector3(0.04, y, 0.05), Vector3(0.98, y, 0.05), Vector2(0.14, 0.04), Vector3.BACK, cut)
		"window":
			_logs(kit, 0.0, 1.0, -1.05, 1.05, bark, cut)
			_logs(kit, 1.8, tall, -1.05, 1.05, bark, cut)
			_logs(kit, 1.0, 1.8, -1.05, -0.42, bark, cut)
			_logs(kit, 1.0, 1.8, 0.42, 1.05, bark, cut)
			for y: float in [1.0, 1.8]:
				kit.board(Vector3(-0.44, y, 0), Vector3(0.44, y, 0), Vector2(0.24, 0.04), Vector3.UP, planks)
			for x: float in [-0.42, 0.42]:
				kit.board(Vector3(x, 1.0, 0), Vector3(x, 1.8, 0), Vector2(0.24, 0.04), Vector3.RIGHT, planks)
		"rail":
			_logs(kit, 0.0, 1.0, -1.05, 1.05, bark, cut)
		"frame":
			for x: float in [-0.94, 0.94]:
				kit.pole(Vector3(x, 0, 0), Vector3(x, tall - 0.06, 0), 0.085, bark, cut)
			kit.pole(Vector3(-1.1, tall - 0.08, 0), Vector3(1.1, tall - 0.08, 0), 0.08, bark, cut)
			for x: float in [-1.0, 1.0]:
				kit.pole(Vector3(x * 0.92, tall - 0.62, 0), Vector3(x * 0.45, tall - 0.12, 0), 0.045, bark, cut)
		"gable":
			for k in 6:
				var y := 0.1 + k * 0.2
				kit.pole(Vector3(-1.0 + y / STEP * CELL - 0.05, y, 0), Vector3(1.05, y, 0), 0.1, bark, cut)
		"roof":
			var low := Vector3(0, -0.02, 1.0)
			var high := Vector3(0, STEP - 0.02, -1.0)
			for x: float in [-0.9, -0.3, 0.3, 0.9]:
				kit.pole(low + Vector3(x, 0, 0) - (high - low) * 0.09, high + Vector3(x, 0, 0), 0.045, bark, cut)
			for t: float in [0.05, 0.35, 0.65, 0.95]:
				kit.pole(low.lerp(high, t) + Vector3(-1.02, 0.06, 0), low.lerp(high, t) + Vector3(1.02, 0.06, 0), 0.03, cut)
			thatch(kit, low, high, 2.02, land)
		"broken":
			# Poles that came loose and splintered, before the middle of what they belong to.
			for k in 7:
				var at := Vector3(-0.75 + k * 0.25, 0.35 * sin(k * 2.7), 0.13 + 0.03 * (k % 2))
				var long := Vector3(0.16 * sin(k * 4.1), 0.42 + 0.2 * sin(k * 1.9), 0.06 * sin(k * 3.3))
				kit.pole(at - long, at + long, 0.035, bark, cut, 0.35)
				kit.pole(at + long * 0.8, at + long * 1.35 + Vector3(0.07 * sin(k * 5.0), 0, 0.05), 0.016, cut, null, 0.2)
		"stairs":
			for x: float in [-0.78, 0.78]:
				kit.board(Vector3(x, 0.0, 1.0), Vector3(x, tall, -1.0), Vector2(0.07, 0.26), Vector3.UP, planks)
			for k in 10:
				var t := (k + 0.5) / 10.0
				kit.board(Vector3(-0.8, t * tall + 0.08, 1.0 - t * CELL), Vector3(0.8, t * tall + 0.08, 1.0 - t * CELL), Vector2(0.24, 0.05), Vector3.UP, planks)
	return kit.mesh()


## The species whose bark the logs of buildings wear.
const OAK := 7


## Logs laid on each other, thick end about in turn.
static func _logs(kit: Kit, low: float, high: float, left: float, right: float, bark: Material, cut: Material) -> void:
	var count := roundi((high - low) / 0.2)
	for k in count:
		var y := low + (k + 0.5) * (high - low) / count
		var ends := [Vector3(left, y, 0), Vector3(right, y, 0)]
		kit.pole(ends[k % 2], ends[1 - k % 2], 0.112, bark, cut)


## Four courses of straw between two edges, each over the one below, with loose ends at its foot.
static func thatch(kit: Kit, low: Vector3, high: Vector3, wide: float, land: Landscape) -> void:
	var up := (high - low).normalized()
	var out := Vector3.RIGHT.cross(up)
	out *= signf(out.y)
	var loose := Landscape.plain(Color(0.60, 0.50, 0.33))
	for k in 4:
		var foot := low.lerp(high, k / 4.0 - 0.1) + out * 0.13
		var head := low.lerp(high, (k + 1) / 4.0 + 0.02) + out * 0.08
		kit.board(foot, head, Vector2(wide, 0.07), out, land.thatch_material(), true)
		for j in roundi(wide * 24.0):
			var x := wide * ((j + 0.5) / roundi(wide * 24.0) - 0.5)
			var stray := sin(j * 12.99 + k * 78.2 + x * 41.0)
			var end := foot + Vector3(x + stray * 0.03, 0, 0) - up * (0.05 + 0.07 * absf(stray)) + out * (0.02 * stray)
			kit.pole(end, foot + Vector3(x, 0, 0) + up * 0.12 + out * (0.025 * stray + 0.02), 0.007, loose, null, 0.8)
