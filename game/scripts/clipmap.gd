## Square grids of doubling cells about the camera, for the ground and for the sea.
class_name Clipmap
extends Node3D

const HALF := 96

var _levels: Array[MeshInstance3D] = []


## `finest` is the side of the smallest cells, in meters.
func setup(material: Material, levels: int, finest: float, shadows: bool) -> void:
	material.set_shader_parameter("half_cells", float(HALF))
	var full := _grid(0)
	# The finer grid hides the middle of the others; a margin remains for its snapping.
	var ring := _grid(HALF / 2 - 6)
	for k in levels:
		var node := MeshInstance3D.new()
		node.mesh = full if k == 0 else ring
		node.material_override = material
		node.set_instance_shader_parameter("cell", finest * pow(2.0, k))
		node.extra_cull_margin = 16384.0
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows and k < 6 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.set_meta("cell", finest * pow(2.0, k))
		add_child(node)
		_levels.append(node)


func follow(eye: Vector3) -> void:
	var inner := Vector3(0, 0, -1)
	for node in _levels:
		var step: float = node.get_meta("cell") * 2.0
		node.global_position = Vector3(snappedf(eye.x, step), 0.0, snappedf(eye.z, step))
		node.set_instance_shader_parameter("inner", inner)
		inner = Vector3(node.global_position.x, node.global_position.z, HALF * step * 0.5)


func _grid(hole: int) -> ArrayMesh:
	var side := 2 * HALF + 1
	var points := PackedVector3Array()
	points.resize(side * side)
	for j in side:
		for i in side:
			points[j * side + i] = Vector3(i - HALF, 0, j - HALF)
	var indices := PackedInt32Array()
	for j in side - 1:
		for i in side - 1:
			var far := maxi(maxi(absi(i - HALF), absi(i + 1 - HALF)), maxi(absi(j - HALF), absi(j + 1 - HALF)))
			if far <= hole:
				continue
			var a := j * side + i
			# The diagonals alternate, so that ridges do not all lean one way.
			if (i + j) % 2 == 0:
				indices.append_array([a, a + 1, a + side + 1, a, a + side + 1, a + side])
			else:
				indices.append_array([a, a + 1, a + side, a + 1, a + side + 1, a + side])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
