## What marks the special places of the world from afar (`EmbrumeWorld.sites`): rock, wood or ice
## that stands behind them, and the smoke of a crater.
class_name Landmarks
extends Node3D

## Side of the cells that a surface is cut out of, in meters.
const CELL := 1.3
const PUFFS := 72
## Colour of the shader by form: rock, wood or ice.
const STUFF := {needle = 0, arch = 0, stump = 1}

var _landscape: Landscape
## Those that stop a walker: node by form.
var _solids := {}


func setup(landscape: Landscape) -> void:
	_landscape = landscape
	for site: Dictionary in landscape.world.sites():
		var node: Node3D = _smoke() if site.form == "crater" else _solid(site.form)
		if not node:
			continue
		node.name = site.id.to_pascal_case()
		node.position = site.mark
		# The z of the form looks the way that the site does.
		node.rotation.y = atan2(site.direction.x, site.direction.z) if site.form != "crater" else 0.0
		node.add_to_group(Crossing.ADRIFT)
		add_child(node)
		if site.form != "crater":
			_solids[site.form] = node


func _solid(form: String) -> MeshInstance3D:
	var mesh := EmbrumeLandmark.mesh(form, CELL)
	if not mesh:
		return null
	var node := MeshInstance3D.new()
	node.mesh = mesh
	var material := ShaderMaterial.new()
	if STUFF.has(form):
		material.shader = load("res://shaders/landmark.gdshader")
		material.set_shader_parameter("stuff", STUFF[form])
		for part: String in ["ground_a", "ground_b", "tile_size"]:
			material.set_shader_parameter(part, _landscape.ground_parameter(part))
	else:
		material.shader = load("res://shaders/ice.gdshader")
		material.set_shader_parameter("floes", false)
	node.material_override = material
	return node


## A plume that leans with the wind.
func _smoke() -> MultiMeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = quad
	many.instance_count = PUFFS
	for k in PUFFS:
		many.set_instance_transform(k, Transform3D.IDENTITY)
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.custom_aabb = AABB(Vector3(-1400, -20, -1400), Vector3(2800, 1100, 2800))
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/smoke.gdshader")
	material.set_shader_parameter("puffs", PUFFS)
	node.material_override = material
	return node


## Moves a walker out of what stands there.
func push_out(at: Vector3, radius := 0.35) -> Vector3:
	for form: String in _solids:
		var node: Node3D = _solids[form]
		var off := at - node.position
		if Vector2(off.x, off.z).length_squared() < 8000.0:
			at += node.basis * EmbrumeLandmark.push(form, node.basis.inverse() * off, radius)
	return at
