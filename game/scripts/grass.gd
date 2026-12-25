## Two squares of grass tufts about the camera: fine and close, coarse and farther.
class_name Grass
extends Node3D


func _ready() -> void:
	_field(170, 0.24, Vector2(0.0, 20.0), 16)
	_field(210, 0.55, Vector2(20.0, 57.0), 11)


func _field(side: int, spacing: float, reach: Vector2, blades: int) -> void:
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/grass.gdshader")
	material.set_shader_parameter("side", side)
	material.set_shader_parameter("spacing", spacing)
	material.set_shader_parameter("reach", reach)
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = _tuft(blades, spacing)
	multi.instance_count = side * side
	var buffer := PackedFloat32Array()
	buffer.resize(side * side * 12)
	for k in side * side:
		buffer[k * 12] = 1.0
		buffer[k * 12 + 5] = 1.0
		buffer[k * 12 + 10] = 1.0
	multi.buffer = buffer
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(-40000, -500, -9000), Vector3(80000, 2500, 18000))
	add_child(node)


## Curved blades one unit high.
func _tuft(blades: int, spread: float) -> ArrayMesh:
	var random := RandomNumberGenerator.new()
	random.seed = 5
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in blades:
		var turn := random.randf() * TAU
		var lean := Vector3(cos(turn), 0, sin(turn))
		var across := Vector3(-lean.z, 0, lean.x) * random.randf_range(0.003, 0.0055) * (1.0 + spread * 2.4)
		var foot := Vector3(random.randf() - 0.5, 0, random.randf() - 0.5) * spread * 2.0
		var tall := random.randf_range(0.55, 1.0)
		var bend := random.randf_range(0.1, 0.8)
		var rows := []
		for t: float in [0.0, 0.4, 0.75, 1.0]:
			var at := foot + Vector3.UP * t * tall * (1.0 - 0.25 * bend * t) + lean * bend * t * t * 0.6
			rows.append([at - across * (1.0 - t * t), at + across * (1.0 - t * t), t])
		# The last row is one point: a single triangle there.
		for k in 3:
			var a: Array = rows[k]
			var c: Array = rows[k + 1]
			var corners := [[a[0], a[2]], [a[1], a[2]], [c[0], c[2]]]
			if k < 2:
				corners += [[a[1], a[2]], [c[1], c[2]], [c[0], c[2]]]
			for v: Array in corners:
				tool.set_normal(lean)
				tool.set_uv(Vector2(0, v[1]))
				tool.add_vertex(v[0])
	# Corners shared by triangles are worked out once.
	tool.index()
	return tool.commit()
