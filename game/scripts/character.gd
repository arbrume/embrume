## The body of the castaway, a man or a woman, and what it does (`tools/character.py`).
##
## The extension moves it (`native/motion`): it gets about as captured people do, on feet that
## hold where they stand, and does other things meanwhile.
class_name Character
extends Node3D

## A foot comes down, at so many meters per second.
signal stepped(pace: float)

const PEOPLE: Array[String] = ["man", "woman"]
## Made by `tools/gait.py`.
const MOVEMENTS := "res://characters/people.motion"
## Things done once: the movement, its part in seconds, its speed, whether the legs take part.
const DEEDS := {
	take = ["take", 0.0, 0.83, 1.1, true],
	chop = ["chop", 0.3, 0.97, 1.6, true],
	eat = ["eat", 0.0, 1.33, 1.1, false],
	land = ["land", 0.07, 1.0, 1.5, true],
}
## Movements of the whole body that go on, and the second at which they begin.
const STATES := {swim = 0.0, float = 0.0, sit = 0.0, fall = 0.0, jump = 0.13}

static var _movements: Movements

var who := ""

var _model: Node3D
var _mover: PersonMover
var _tool: BoneAttachment3D
var _tools_shown := ""
var _meshes: Array[MeshInstance3D] = []
var _led := false


func setup(which: String) -> void:
	who = which
	if _movements == null:
		_movements = Movements.new()
		_movements.read(MOVEMENTS)
	_model = (load("res://characters/%s.glb" % who) as PackedScene).instantiate()
	add_child(_model)
	# The models look to +Z, the game to -Z.
	_model.rotation.y = PI
	for player: AnimationPlayer in _model.find_children("*", "AnimationPlayer"):
		player.free()
	_mover = _movements.mover(skeleton())
	for side in 2:
		_mover.hand(side, "open")
	for mesh: MeshInstance3D in _model.find_children("*", "MeshInstance3D"):
		_meshes.append(mesh)
		# The bounds are those of the rest pose: leave room to swim and swing.
		mesh.extra_cull_margin = 1.0
		for k in mesh.mesh.get_surface_count():
			mesh.set_surface_override_material(k, _material(mesh.mesh.surface_get_material(k)))
	_stand(0.0)


## One whom nobody leads stands and breathes.
func _process(delta: float) -> void:
	if not _led:
		_stand(delta)


func _stand(delta: float) -> void:
	_mover.advance(delta, Vector3.ZERO, 0.0, Vector3.ZERO, Vector3.ZERO, 0.0, false, 0.0, Vector2.ZERO, Callable())


func skeleton() -> Skeleton3D:
	return _model.find_children("*", "Skeleton3D")[0]


## The same look in the light of the game (`object.gdshader`).
func _material(from: BaseMaterial3D) -> ShaderMaterial:
	var to := Landscape.painted(from.roughness)
	if from.albedo_texture:
		to.set_shader_parameter("albedo_map", from.albedo_texture)
	if from.normal_enabled:
		to.set_shader_parameter("normal_map", from.normal_texture)
	if from.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		to.set_shader_parameter("cutoff", from.alpha_scissor_threshold)
	return to


## Puts a tool in the right hand, its handle along Y and its edge along -Z.
func hold(tool: Node3D) -> void:
	var bones := skeleton()
	_tool = BoneAttachment3D.new()
	bones.add_child(_tool)
	_tool.bone_name = "hand_r"
	_tool.add_child(tool)
	var place := func(bone: String) -> Vector3: return bones.get_bone_global_rest(bones.find_bone(bone)).origin
	var hand: Vector3 = place.call("hand_r")
	var fingers: Vector3 = (place.call("middle_01_r") - hand).normalized()
	var thumb: Vector3 = (place.call("index_01_r") - place.call("pinky_01_r")).normalized()
	var palm := fingers.cross(thumb).normalized()
	thumb = palm.cross(fingers)
	tool.transform = Transform3D(Basis(thumb.cross(-fingers), thumb, -fingers), fingers * 0.085 + palm * 0.03 + thumb * 0.12)


func tool(which: String) -> Node3D:
	return _tool.get_child(0).get_node(which)


## Shows one of the tools in the hand, or none for an empty name.
func armed(which: String) -> void:
	for part in _tool.get_child(0).get_children():
		part.visible = part.name == which
	if which != _tools_shown:
		_tools_shown = which
		_mover.hand(1, "open" if which == "" else "grip")


## Only the shadow stays when one looks through the eyes of the castaway.
func seen(shown: bool) -> void:
	for mesh in _meshes:
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shown else GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


## Puts the pack on, or takes it off.
func carry(pack: bool) -> void:
	for mesh in _meshes:
		for k in mesh.mesh.get_surface_count():
			var from: BaseMaterial3D = mesh.mesh.surface_get_material(k)
			if from.resource_name == "pack":
				var none := StandardMaterial3D.new()
				none.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				none.albedo_color.a = 0.0
				mesh.set_surface_override_material(k, _material(from) if pack else none)


## Does something once. The legs take part when the castaway stands.
func act(deed: String) -> void:
	var part: Array = DEEDS[deed]
	_mover.act(part[0], part[1], part[2], part[3], part[4], false)


func acting() -> bool:
	return _mover.left() > 0.0


## Forgets where the feet stood: the castaway is somewhere else now.
func placed() -> void:
	_mover.place()


## Stands on a level place, or goes on with one of `STATES`.
func stay(delta: float, state := "") -> void:
	_led = true
	_mover.turn_to(state, STATES.get(state, 0.0))
	_stand(delta)


## Goes on over the ground, coming to the heading `facing`. `wanted` is the velocity the keys ask for,
## `gaze` where the eyes go from the heading, `ground` gives the direction of the ground at a
## place and its height as w.
func walk(delta: float, velocity: Vector3, wanted: Vector3, facing: float, airborne: bool, wade: float, gaze: Vector2, ground: Callable) -> void:
	_led = true
	var state := "jump" if airborne else ""
	_mover.turn_to(state, STATES.get(state, 0.0))
	_mover.advance(delta, global_position, global_rotation.y + PI, velocity, wanted, facing + PI, airborne, wade, gaze, ground)
	var steps := _mover.steps()
	var pace := Vector2(velocity.x, velocity.z).length()
	for side in 2:
		if steps & (1 << side) and pace > 0.25:
			stepped.emit(pace)
