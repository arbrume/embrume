## Meshes made in code: logs, stones, hulls, sails.
class_name Shapes


static func log_mesh(length: float, radius: float, taper := 0.9, bark: Material = null, cut: Material = null) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SIDES := 14
	const RINGS := 6
	var at := func(ring: int, side: int) -> Vector3:
		var t := float(ring) / RINGS
		var a := TAU * side / SIDES
		var r := radius * lerpf(1.0, taper, t) * (1.0 + 0.05 * sin(a * 3.0 + ring) + 0.03 * sin(a * 5.0 - 2.0 * ring))
		return Vector3(cos(a) * r, sin(a) * r, (t - 0.5) * length)
	for ring in RINGS:
		for side in SIDES:
			for c: Array in [[0, 0], [0, 1], [1, 1], [0, 0], [1, 1], [1, 0]]:
				var p: Vector3 = at.call(ring + c[0], side + c[1])
				tool.set_normal(Vector3(p.x, p.y, 0).normalized())
				tool.set_uv(Vector2(float(side + c[1]) / SIDES * roundf(maxf(TAU * radius / 0.5, 1.0)), p.z / 0.5))
				tool.add_vertex(p)
	tool.generate_tangents()
	var mesh := tool.commit()
	tool.clear()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for end in 2:
		var ring := end * RINGS
		var facing := Vector3(0, 0, 1 if end == 1 else -1)
		var middle := Vector3(0, 0, (end - 0.5) * length)
		for side in SIDES:
			var fan := [middle, at.call(ring, side + 1), at.call(ring, side)]
			if end == 0:
				fan = [middle, at.call(ring, side), at.call(ring, side + 1)]
			for p: Vector3 in fan:
				tool.set_normal(facing)
				tool.set_uv(Vector2(p.x, p.y) / (radius * 2.2) + Vector2(0.5, 0.5))
				tool.add_vertex(p)
	tool.commit(mesh)
	if bark:
		mesh.surface_set_material(0, bark)
	if cut:
		mesh.surface_set_material(1, cut)
	return mesh


static func stone(radius: float, seed_value: int) -> ArrayMesh:
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 1.4
	sphere.radial_segments = 20
	sphere.rings = 12
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 0.9 / radius
	var arrays := sphere.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for k in points.size():
		points[k] *= 1.0 + 0.45 * noise.get_noise_3dv(points[k])
	arrays[Mesh.ARRAY_VERTEX] = points
	var rough := ArrayMesh.new()
	rough.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var tool := SurfaceTool.new()
	tool.create_from(rough, 0)
	tool.generate_normals()
	return tool.commit()


## Half breadth and height of the keel and of the rail of a double-ended hull at `t`, -1 at
## the stern and 1 at the bow.
static func hull_section(t: float, beam: float, depth: float) -> Vector3:
	var a := absf(t)
	var half := beam * 0.5 * pow(maxf(1.0 - pow(a, 2.6), 0.0), 0.75)
	var keel := depth * 0.95 * pow(a, 5.0)
	var rail := depth * (1.0 + 0.75 * pow(a, 3.0))
	return Vector3(half, keel, rail)


## A lofted shell of strakes, seen from both sides.
static func hull(length: float, beam: float, depth: float, thickness: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	const STATIONS := 28
	const STRAKES := 8
	var at := func(i: int, j: int, inset: float) -> Vector3:
		var t := clampf(float(i) / STATIONS * 2.0 - 1.0, -0.995, 0.995)
		var s := hull_section(t, beam, depth)
		# `j` goes from one rail under the keel to the other.
		var u := float(j) / STRAKES * 2.0 - 1.0
		var x := signf(u) * maxf(s.x - inset, 0.0) * pow(absf(u), 0.55)
		var y := lerpf(s.y + inset, s.z, pow(absf(u), 1.9))
		return Vector3(x, y, -t * (length * 0.5 - inset))
	for shell in 2:
		var inset := thickness * shell
		for i in STATIONS:
			for j in STRAKES:
				var q := [at.call(i, j, inset), at.call(i + 1, j, inset), at.call(i + 1, j + 1, inset), at.call(i, j + 1, inset)]
				var order := [0, 1, 2, 0, 2, 3] if shell == 0 else [0, 2, 1, 0, 3, 2]
				for k: int in order:
					var p: Vector3 = q[k]
					tool.set_uv(Vector2(p.z * 0.5, float(j + (1 if k >= 2 else 0)) * 0.25))
					tool.set_smooth_group(shell)
					tool.add_vertex(p)
	# The rail closes the two shells.
	for side in 2:
		var j := side * STRAKES
		for i in STATIONS:
			var q := [at.call(i, j, 0.0), at.call(i + 1, j, 0.0), at.call(i + 1, j, thickness), at.call(i, j, thickness)]
			for k: int in ([0, 1, 2, 0, 2, 3] if side == 1 else [0, 2, 1, 0, 3, 2]):
				tool.set_uv(Vector2(q[k].z * 0.5, q[k].x))
				tool.set_smooth_group(2)
				tool.add_vertex(q[k])
	tool.generate_normals()
	tool.generate_tangents()
	return tool.commit()


## A square sail one unit wide and high, hung from its top edge; `sail.gdshader` fills it.
static func sail() -> ArrayMesh:
	var plane := PlaneMesh.new()
	plane.size = Vector2(1, 1)
	plane.orientation = PlaneMesh.FACE_Z
	plane.subdivide_width = 16
	plane.subdivide_depth = 16
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, plane.get_mesh_arrays())
	return mesh


static func rod(length: float, radius: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.height = length
	mesh.top_radius = radius * 0.85
	mesh.bottom_radius = radius
	mesh.radial_segments = 12
	return mesh
