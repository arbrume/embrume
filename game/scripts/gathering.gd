## Things to pick up. Each cell of the ground holds at most one, drawn from its place, so
## that only what was taken has to be remembered. The tufts of tall grass can be plucked too.
class_name Gathering
extends Node3D

const CELL := 4.0
const REACH := 9

var landscape: Landscape
var taken := {}

var _shown := {}
var _meshes := {}
var _last := Vector2i(1 << 30, 0)


func setup(land: Landscape) -> void:
	landscape = land
	var grey := Landscape.plain(Color(0.36, 0.34, 0.31), 0.95)
	var dark := Landscape.plain(Color(0.13, 0.12, 0.12), 0.35)
	var shell := Landscape.plain(Color(0.07, 0.08, 0.13), 0.3)
	var husk := Landscape.plain(Color(0.30, 0.20, 0.11), 0.95)
	_meshes["stone"] = _with(Shapes.stone(0.11, 3), grey)
	_meshes["flint"] = _with(Shapes.stone(0.07, 11), dark)
	_meshes["mussel"] = _with(Shapes.stone(0.045, 23), shell)
	_meshes["coconut"] = _with(Shapes.stone(0.12, 31), husk)
	_meshes["mushroom"] = landscape.forest.thing("cep")
	_meshes["stick"] = Shapes.log_mesh(0.95, 0.018, 0.6, landscape.wood_material("cut"), landscape.wood_material("cut"))
	_meshes["fibre"] = _with(_reeds(Color(0.50, 0.46, 0.20)), null)
	_meshes["berries"] = _with(_bush(), null)
	for kind: String in Seams.kinds():
		_meshes[kind] = Seams.look(kind, land)


func _with(mesh: ArrayMesh, material: Material) -> ArrayMesh:
	if material:
		for k in mesh.get_surface_count():
			mesh.surface_set_material(k, material)
	return mesh


func _reeds(color: Color) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var random := RandomNumberGenerator.new()
	random.seed = 9
	for b in 42:
		var turn := random.randf() * TAU
		var lean := Vector3(cos(turn), 0, sin(turn))
		var across := Vector3(-lean.z, 0, lean.x) * 0.006
		var foot := lean * random.randf() * 0.12
		var tall := random.randf_range(0.7, 1.35)
		var bend := random.randf_range(0.05, 0.4)
		for k in 4:
			var t := k / 4.0
			var u := (k + 1) / 4.0
			var a := foot + Vector3.UP * t * tall + lean * bend * t * t
			var c := foot + Vector3.UP * u * tall + lean * bend * u * u
			for p: Vector3 in [a - across, a + across, c - across, a + across, c + across, c - across]:
				tool.set_color(color * lerpf(0.5, 1.1, t))
				tool.set_normal((lean + Vector3.UP).normalized())
				tool.add_vertex(p)
	tool.set_material(Landscape.painted(0.8))
	return tool.commit()


func _bush() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var random := RandomNumberGenerator.new()
	random.seed = 4
	for b in 420:
		var berry := b % 14 == 0
		var at := Vector3(random.randfn(0, 0.2), random.randf_range(0.05, 0.42), random.randfn(0, 0.2))
		at.y *= exp(-2.0 * (at.x * at.x + at.z * at.z))
		var a := random.randf() * TAU
		var side := Vector3(cos(a), random.randf_range(-0.3, 0.5), sin(a)).normalized() * (0.014 if berry else 0.034)
		var up := side.cross(Vector3(random.randf() - 0.5, 1, random.randf() - 0.5)).normalized() * (0.014 if berry else 0.02)
		var color := Color(0.05, 0.03, 0.14) if berry else Color(0.08, 0.17, 0.05).lerp(Color(0.16, 0.24, 0.06), random.randf())
		for p: Vector3 in [at - side, at + up, at + side, at - side, at + side, at - up]:
			tool.set_color(color)
			tool.set_normal((Vector3.UP + (p - Vector3(0, 0.1, 0))).normalized())
			tool.add_vertex(p)
	tool.set_material(Landscape.painted(0.6))
	return tool.commit()


static func dice(cell: Vector2i, what: int) -> float:
	return float(hash(Vector3i(cell.x, cell.y, what)) & 0xffffff) / 16777216.0


## What a cell holds: a kind and a place, or nothing.
func _content(cell: Vector2i) -> Dictionary:
	var x := (cell.x + dice(cell, 1)) * CELL
	var z := (cell.y + dice(cell, 2)) * CELL
	var y := landscape.world.height(x, z)
	if y < -1.1 or landscape.world.bare(x, z):
		return {}
	var ground := landscape.world.ground(x, z)
	# Nothing lies in the beds of the streams.
	if ground.w > 15.0:
		return {}
	var raw := Seams.at(landscape, cell, Vector3(x, y, z), ground)
	if not raw.is_empty():
		return raw
	var luck := dice(cell, 3)
	var kind := ""
	if y < 0.35:
		kind = "mussel" if luck < 0.22 and ground.x < 22.0 else ""
	elif y < 2.6:
		kind = "flint" if luck < 0.10 else "stone" if luck < 0.26 else "stick" if luck < 0.36 else ""
		if ground.x > 22.0 and luck > 0.82:
			kind = "coconut"
	elif landscape.world.normal(x, z).y < 0.8:
		kind = "stone" if luck < 0.3 else ""
	elif ground.z < 0.6:
		kind = "stick" if luck < 0.34 else "mushroom" if luck < 0.40 and ground.y > 0.4 else "stone" if luck < 0.45 else ""
	else:
		kind = "fibre" if luck < 0.30 else "berries" if luck < 0.38 and ground.x < 15.0 else "stone" if luck < 0.44 else ""
	return {} if kind == "" else {kind = kind, at = Vector3(x, y, z)}


func follow(eye: Vector3) -> void:
	var center := Vector2i(floori(eye.x / CELL), floori(eye.z / CELL))
	if center == _last:
		return
	_last = center
	for cell: Vector2i in _shown.keys():
		if maxi(absi(cell.x - center.x), absi(cell.y - center.y)) > REACH:
			_shown[cell].queue_free()
			_shown.erase(cell)
	for j in range(center.y - REACH, center.y + REACH + 1):
		for i in range(center.x - REACH, center.x + REACH + 1):
			var cell := Vector2i(i, j)
			if _shown.has(cell) or taken.has(_name(cell)):
				continue
			var content := _content(cell)
			if content.is_empty():
				continue
			var node := MeshInstance3D.new()
			node.mesh = _meshes[content.kind]
			node.set_meta("kind", content.kind)
			node.visibility_range_end = 45.0
			add_child(node)
			var up := landscape.world.normal(content.at.x, content.at.z)
			var turn := Basis(Vector3.UP, dice(cell, 4) * TAU)
			if content.kind != "fibre" and content.kind != "berries" and not content.get("upright", false):
				turn = Basis(Quaternion(Vector3.UP, up)) * turn
			node.transform = Transform3D(turn.scaled(Vector3.ONE * lerpf(0.8, 1.3, dice(cell, 5))), content.at + Vector3(0, 0.02, 0))
			_shown[cell] = node


static func _name(cell: Vector2i) -> String:
	return "%d,%d" % [cell.x, cell.y]


## The thing the player looks at, within reach.
func aimed(eye: Vector3, forward: Vector3) -> Variant:
	var best: Variant = null
	var score := 0.93
	for cell: Vector2i in _shown:
		var to: Vector3 = _shown[cell].global_position + Vector3(0, 0.1, 0) - eye
		if to.length() < 2.9 and to.normalized().dot(forward) > score:
			score = to.normalized().dot(forward)
			best = cell
	return best


## The tuft of grass the player looks at, within reach; empty when there is none.
func tuft(eye: Vector3, forward: Vector3) -> Dictionary:
	var best := {}
	var score := 0.94
	for t: Dictionary in landscape.forest.tufts(eye, 2.9):
		var to: Vector3 = t.at + Vector3(0, t.height * 0.35, 0) - eye
		if to.normalized().dot(forward) > score:
			score = to.normalized().dot(forward)
			best = t
	return best


## Plucks a tuft and tells how much fibre it gives.
func pluck(t: Dictionary) -> int:
	restore("g" + _name(t.cell))
	return 2 if t.height > 0.6 else 1


## Marks a cell as taken, by its name in a saved game. A name that starts with a g is a tuft of
## grass, which is no longer drawn.
func restore(cell: String) -> void:
	taken[cell] = true
	if cell.begins_with("g"):
		var at := cell.substr(1).split(",")
		landscape.forest.pluck(Vector2i(int(at[0]), int(at[1])))


func kind_of(cell: Vector2i) -> String:
	return _shown[cell].get_meta("kind")


func take(cell: Vector2i) -> String:
	var kind := kind_of(cell)
	_shown[cell].queue_free()
	_shown.erase(cell)
	taken[_name(cell)] = true
	return kind
