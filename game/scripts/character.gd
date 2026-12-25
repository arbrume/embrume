## The body of the castaway, a man or a woman, and what it does (`tools/character.py`).
class_name Character
extends Node3D

## A foot comes down, at so many meters per second.
signal stepped(pace: float)

const PEOPLE: Array[String] = ["man", "woman"]
## Meters per second at which the feet of each gait hold the ground.
const GAITS := {walk = 1.55, run = 6.0}
## Things done once: part of the movement that is played, in seconds, and its speed.
const DEEDS := {take = [0.0, 0.83, 1.1], chop = [0.3, 0.97, 1.6], eat = [0.0, 1.33, 1.1]}

var who := ""

var _model: Node3D
var _player: AnimationPlayer
var _tool: BoneAttachment3D
var _deed := 0.0
var _meshes: Array[MeshInstance3D] = []
## Moments of each gait, in seconds, at which a foot meets the ground, and where it was last.
var _contacts := {}
var _was := 0.0


func setup(which: String) -> void:
	who = which
	_model = (load("res://characters/%s.glb" % who) as PackedScene).instantiate()
	add_child(_model)
	# The models look to +Z, the game to -Z.
	_model.rotation.y = PI
	_player = _model.find_children("*", "AnimationPlayer")[0]
	for move in _player.get_animation_list():
		_player.get_animation(move).loop_mode = Animation.LOOP_NONE if DEEDS.has(move) else Animation.LOOP_LINEAR
	for mesh: MeshInstance3D in _model.find_children("*", "MeshInstance3D"):
		_meshes.append(mesh)
		# The bounds are those of the rest pose: leave room to swim and swing.
		mesh.extra_cull_margin = 1.0
		for k in mesh.mesh.get_surface_count():
			mesh.set_surface_override_material(k, _material(mesh.mesh.surface_get_material(k)))
	for gait: String in GAITS:
		_contacts[gait] = _footfalls(gait)
	_player.play("idle")


## Each foot meets the ground where it is farthest ahead of the hips.
func _footfalls(gait: String) -> Array[float]:
	var skeleton: Skeleton3D = _model.find_children("*", "Skeleton3D")[0]
	var out: Array[float] = []
	_player.play(gait)
	for foot: String in ["foot_l", "foot_r"]:
		var bone := skeleton.find_bone(foot)
		var best := -INF
		var when := 0.0
		for k in 40:
			var t := _player.current_animation_length * k / 40.0
			_player.seek(t, true)
			var ahead := skeleton.get_bone_global_pose(bone).origin.z
			if ahead > best:
				best = ahead
				when = t
		out.append(when)
	return out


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
	var skeleton: Skeleton3D = _model.find_children("*", "Skeleton3D")[0]
	_tool = BoneAttachment3D.new()
	skeleton.add_child(_tool)
	_tool.bone_name = "hand_r"
	_tool.add_child(tool)
	var place := func(bone: String) -> Vector3: return skeleton.get_bone_global_rest(skeleton.find_bone(bone)).origin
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


## Whether a movement to do once is known by this name.
func knows(deed: String) -> bool:
	return DEEDS.has(deed)


## Does something once, unless the legs are busy.
func act(deed: String) -> void:
	var part: Array = DEEDS[deed]
	_player.play(deed, 0.1, part[2])
	_player.seek(part[0])
	_deed = (part[1] - part[0]) / part[2]


func acting() -> bool:
	return _deed > 0.0


## Goes on with a movement; the gaits keep up with `speed`, in meters per second.
func advance(delta: float, move: String, speed := 0.0) -> void:
	_deed = maxf(_deed - delta, 0.0)
	if move != "idle":
		_deed = 0.0
	if _deed > 0.0:
		return
	if _player.current_animation != move:
		_player.play(move, 0.22)
		_was = 0.0
	elif GAITS.has(move):
		var at := _player.current_animation_position
		for contact: float in _contacts[move]:
			# The movement turns back to its start.
			if (_was < contact and contact <= at) or (at < _was and (contact > _was or contact <= at)):
				stepped.emit(speed)
		_was = at
	_player.speed_scale = 1.0
	if GAITS.has(move):
		_player.speed_scale = clampf(speed / GAITS[move], 0.4, 2.0)
