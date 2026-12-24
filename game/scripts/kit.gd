## Puts beams, boards and stones together in one mesh, a surface per material.
class_name Kit

var _tools := {}
var _seed := 0


func _tool(material: Material) -> SurfaceTool:
	if not _tools.has(material):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[material] = tool
	return _tools[material]


## Adds the first surfaces of a mesh, each in its material.
func add(mesh: Mesh, at: Transform3D, materials: Array) -> Kit:
	for k in mesh.get_surface_count():
		var part := mesh
		var which := k
		# A tool that holds indices draws nothing of what was added without: none keeps any.
		if not mesh.surface_get_arrays(k)[Mesh.ARRAY_INDEX] == null:
			var flat := SurfaceTool.new()
			flat.create_from(mesh, k)
			flat.deindex()
			part = flat.commit()
			which = 0
		_tool(materials[mini(k, materials.size() - 1)]).append_from(part, which, at)
	return self


## A round piece of wood between two points.
func pole(a: Vector3, b: Vector3, radius: float, bark: Material, cut: Material = null, taper := 0.9) -> Kit:
	# Thin sticks need few sides.
	var sides := 5 if radius < 0.025 else 8 if radius < 0.07 else 12
	return add(Shapes.log_mesh(a.distance_to(b), radius, taper, null, null, sides, 1 if radius < 0.025 else 3), _between(a, b), [bark, cut if cut else bark])


## A sawn board between two points, `size` across and through, its face turned to `face`.
func board(a: Vector3, b: Vector3, size: Vector2, face: Vector3, wood: Material, straw := false) -> Kit:
	_seed += 1
	return add(Shapes.board(Vector3(size.x, size.y, a.distance_to(b)), _seed * 0.37, straw), _between(a, b, face), [wood])


func stone(at: Vector3, radius: float, which: int, material: Material) -> Kit:
	return add(Shapes.stone(radius, which, 12), Transform3D(Basis(Vector3.UP, which * 2.4), at), [material])


static func _between(a: Vector3, b: Vector3, face := Vector3.UP) -> Transform3D:
	var along := (b - a).normalized()
	if absf(along.dot(face)) > 0.98:
		face = Vector3.RIGHT if absf(along.x) < 0.9 else Vector3.BACK
	return Transform3D(Basis.looking_at(along, face), (a + b) * 0.5)


func mesh() -> ArrayMesh:
	var out := ArrayMesh.new()
	for material: Material in _tools:
		_tools[material].commit(out)
		out.surface_set_material(out.get_surface_count() - 1, material)
	return out
