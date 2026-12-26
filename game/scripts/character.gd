## The body of the castaway, a man or a woman, and what it does (`tools/character.py`).
##
## The extension moves it (`native/motion`): it gets about as captured people do, on feet that
## hold where they stand, and does other things meanwhile.
class_name Character
extends Node3D

## A foot comes down, at so many meters per second.
signal stepped(pace: float)

## Render layer of the body, which casts no shadow of its own torch.
const LAYER := 2
const PEOPLE: Array[String] = ["man", "woman"]
## Made by `tools/gait.py`.
const MOVEMENTS := "res://characters/people.motion"
## Things done: the movement, its part in seconds, its speed, whether the legs take part, and
## whether it goes on until `keep("")`.
const DEEDS := {
	chop = ["chop", 0.0, 9.0, 1.75, true, false],
	cast = ["cast", 0.0, 9.0, 1.3, true, false],
	angle = ["angle", 0.0, 9.0, 1.0, true, true],
	reel = ["reel", 0.0, 9.0, 1.0, true, true],
	throw = ["throw", 0.0, 9.0, 1.6, true, false],
	paddle = ["paddle", 0.0, 9.0, 1.0, false, true],
	build = ["build", 0.0, 9.0, 1.3, true, false],
	gather = ["gather", 0.0, 9.0, 1.5, true, false],
	pluck = ["pluck", 0.0, 9.0, 1.7, true, false],
	eat = ["eat", 0.0, 9.0, 1.1, false, false],
	land = ["land", 0.07, 1.0, 1.5, true, false],
	land_hard = ["land_hard", 0.0, 9.0, 1.2, true, false],
	lie = ["lie", 0.0, 9.0, 1.1, true, true],
	get_up = ["rise", 0.9, 9.0, 1.1, true, false],
	lie_still = ["wake", 0.0, 0.1, 1.0, true, true],
	sit_up = ["wake", 0.8, 2.8, 0.57, true, true],
	stand_up = ["wake", 2.8, 9.0, 0.62, true, true],
	# For a fight.
	strike = ["strike", 0.0, 9.0, 1.5, true, false],
	thrust = ["thrust", 0.0, 9.0, 1.42, true, false],
	guard_axe = ["guard_axe", 0.0, 9.0, 1.0, true, true],
	guard_spear = ["guard_spear", 0.0, 9.0, 1.0, true, true],
	guard_bare = ["guard_bare", 0.0, 9.0, 1.0, true, true],
	parry = ["parry", 0.0, 9.0, 1.2, true, false],
	dodge = ["dodge_right", 0.0, 9.0, 1.3, true, false],
	dodge_right = ["dodge_right", 0.0, 9.0, 1.3, true, false],
	dodge_left = ["dodge_left", 0.0, 9.0, 1.3, true, false],
	dodge_back = ["dodge_back", 0.0, 9.0, 1.3, true, false],
	dodge_forward = ["dodge_forward", 0.0, 9.0, 1.3, true, false],
	stagger = ["stagger", 0.0, 9.0, 1.2, true, false],
	fall = ["topple", 0.0, 9.0, 1.2, true, true],
	rise = ["rise", 0.3, 9.0, 1.3, true, false],
}
## Movements of the whole body that go on, and the second at which they begin.
const STATES := {swim = 0.0, float = 0.0, sit = 0.0, fall = 0.0, jump = 0.13, paddle = 0.0, steer = 0.0, hoist = 0.0}
## What the left hand holds too, and where on the handle: the axe and the rod.
const PAIRED := {axe = -0.25, rod = -0.20}
## Deeds in which both hands are on it.
const TWO_HANDED: Array[String] = ["chop", "cast", "angle", "reel", "guard_axe"]
## How far under its middle a tool is held.
const HELD := 0.12
## Upward speed under which a jump is a fall, in meters per second.
const FALLS := -5.5
## Where a tool points while something is done with it, seen from the body: ahead and up, or
## `LEFT` along the line of both hands. And how far behind its middle it is held.
const LEFT := Vector3.ZERO
const POINTED := {guard_axe = [Vector3(0.15, 1, 0.45), 0.02], guard_spear = [LEFT, 0.40], thrust = [Vector3(0, -0.06, 1), 0.40], throw = [Vector3(0, 0.12, 1), 0.05]}

static var _movements: Movements

var who := ""

var _model: Node3D
var _mover: PersonMover
var _tool: BoneAttachment3D
var _tools_shown := ""
var _clenched := [false, false]
var _meshes: Array[MeshInstance3D] = []
var _led := false
## The middle of what each hand closes around, seen from the hand.
var _grasps := [Vector3.ZERO, Vector3.ZERO]
## The way a tool lies in the right hand.
var _lie := Basis()
var _deed := ""
var _pace := 0.0
var _share := 0.0
## How far the spear is turned from the way it lies in the hand, and what it was turned for last.
var _pointing := 0.0
var _pointed: Array = POINTED.guard_spear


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
		_palm("r" if side else "l")
	for mesh: MeshInstance3D in _model.find_children("*", "MeshInstance3D"):
		mesh.layers = LAYER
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
	_tool = BoneAttachment3D.new()
	skeleton().add_child(_tool)
	_tool.bone_name = "hand_r"
	_tool.add_child(tool)
	_lie = _palm("r")
	tool.transform = Transform3D(_lie, _grasps[1] + _lie.y * HELD)


## The way a handle lies in a hand: along Y towards the thumb, its edge along -Z with the fingers.
func _palm(side: String) -> Basis:
	var bones := skeleton()
	var place := func(bone: String) -> Vector3: return bones.get_bone_global_rest(bones.find_bone("%s_%s" % [bone, side])).origin
	var hand: Vector3 = place.call("hand")
	var fingers: Vector3 = (place.call("middle_01") - hand).normalized()
	var thumb: Vector3 = (place.call("index_01") - place.call("pinky_01")).normalized()
	var palm := fingers.cross(thumb).normalized() * (1.0 if side == "r" else -1.0)
	thumb = palm.cross(fingers) * (1.0 if side == "r" else -1.0)
	_grasps[int(side == "r")] = fingers * 0.085 + palm * 0.03
	return Basis(thumb.cross(-fingers), thumb, -fingers)


## Where a hand closes around something, in the world.
func grasp(side: int) -> Vector3:
	var bones := skeleton()
	return bones.global_transform * bones.get_bone_global_pose(bones.find_bone("hand_r" if side else "hand_l")) * (_grasps[side] as Vector3)


## The right hand holds on to a place in the world, until `free_hand`.
func take_hold(at: Vector3) -> void:
	var bones := skeleton()
	var turn := bones.get_bone_global_pose(bones.find_bone("hand_r")).basis
	_mover.hold(1, bones.global_transform.affine_inverse() * at - turn * (_grasps[1] as Vector3), 1.0)


func free_hand() -> void:
	_mover.hold(1, Vector3.ZERO, 0.0)


func tool(which: String) -> Node3D:
	return _tool.get_child(0).get_node(which)


## Shows one of the tools in the hand, or none for an empty name.
func armed(which: String) -> void:
	for part in _tool.get_child(0).get_children():
		part.visible = part.name == which
	if which != _tools_shown:
		_tools_shown = which
		_close()


## Closes the hands around something else than a tool, or opens them.
func clench(right: bool, left: bool) -> void:
	_clenched = [left, right]
	_close()


func _close() -> void:
	_mover.hand(0, "grip" if _clenched[0] or PAIRED.has(_tools_shown) or _pointing > 0.5 and _pointed[0] == LEFT else "open")
	_mover.hand(1, "grip" if _clenched[1] or _tools_shown != "" else "open")


## Brings the feet together over the floor of a narrow hull, whose height is seen from the body.
func narrow(share := 1.0, floor_at := 0.0) -> void:
	_mover.narrow(share, floor_at)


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


## Does one of `DEEDS`. The legs take part when the castaway stands, and always in those that carry
## him along: see `carried`.
func act(deed: String) -> void:
	# Nobody bends to the ground on the way.
	if deed == "gather" and _pace > 0.5:
		deed = "pluck"
	_deed = deed
	var part: Array = DEEDS[deed]
	_mover.act(part[0], part[1], part[2], part[3], part[4], part[5])


## Goes on with a deed until told another; with none, ends the one that goes on.
func keep(deed: String) -> void:
	if deed == "" and DEEDS.get(_deed, [0, 0, 0, 0, 0, false])[5]:
		_mover.rest()
	elif deed != "" and not acting(deed):
		act(deed)


func acting(deed := "") -> bool:
	return _mover.left() > 0.0 and (deed == "" or deed == _deed)


## Whether the castaway lies on the ground after a fall, or is on the way there or back.
func down() -> bool:
	return acting("fall") or acting("rise")


## Velocity at which a leap, a blow or a fall carries the castaway along, in the world.
func carried() -> Vector3:
	var v := _mover.carried()
	return _model.global_basis * Vector3(v.x, 0, v.y)


## Ends what is being done, as soon as the body comes back from it.
func leave() -> void:
	_mover.rest()


## Bears the upper body as in a movement that goes on, over what the legs do; an arm with a tool is
## left alone.
func bear(how: String, share := 1.0) -> void:
	_mover.bear(how, share, 1.0 if _tools_shown == "" else 0.0)


## Leans the whole body ahead, in radians.
func lean(ahead: float) -> void:
	_mover.bow(Vector2(0, ahead))


## Forgets where the feet stood: the castaway is somewhere else now.
func placed() -> void:
	_mover.place()


## Stands on a level place, or goes on with one of `STATES`.
func stay(delta: float, state := "") -> void:
	_led = true
	_pace = 0.0
	bear("", 0.0)
	lean(0.0)
	_both_hands(delta)
	_mover.turn_to(state, STATES.get(state, 0.0))
	_stand(delta)
	_point(delta)


## Goes on over the ground, coming to the heading `facing`. `wanted` is the velocity the keys ask for,
## `gaze` where the eyes go from the heading, `ground` gives the direction of the ground at a
## place and its height as w.
func walk(delta: float, velocity: Vector3, wanted: Vector3, facing: float, airborne: bool, wade: float, gaze: Vector2, ground: Callable) -> void:
	_led = true
	_pace = Vector2(velocity.x, velocity.z).length()
	_both_hands(delta)
	var state := "" if not airborne else "fall" if velocity.y < FALLS else "jump"
	_mover.turn_to(state, STATES.get(state, 0.0))
	_mover.advance(delta, global_position, global_rotation.y + PI, velocity, wanted, facing + PI, airborne, wade, gaze, ground)
	_point(delta)
	var steps := _mover.steps()
	for side in 2:
		if steps & (1 << side) and _pace > 0.25:
			stepped.emit(_pace)


## The left hand comes to the handle while the tool is used.
func _both_hands(delta: float) -> void:
	var used := acting() and PAIRED.has(_tools_shown) and _deed in TWO_HANDED
	_share = move_toward(_share, float(used), delta * 7.0)
	if _tool:
		var held := (_tool.get_child(0) as Node3D).transform
		if PAIRED.has(_tools_shown):
			held *= tool(_tools_shown).transform * Transform3D(Basis(), Vector3(0, PAIRED[_tools_shown], 0))
		_mover.pair(held.origin, _grasps[0], smoothstep(0.0, 1.0, _share))


## Turns the tool in the hand to where it must point.
func _point(delta: float) -> void:
	if _tool == null:
		return
	var used := _tools_shown in ["axe", "spear"] and acting() and POINTED.has(_deed)
	if used:
		_pointed = POINTED[_deed]
	var was := _pointing
	_pointing = move_toward(_pointing, float(used), delta * 7.0)
	if (was > 0.5) != (_pointing > 0.5):
		_close()
	if _pointing <= 0.0 and was <= 0.0:
		return
	var bones := skeleton()
	var hand := bones.global_basis * bones.get_bone_global_pose(bones.find_bone("hand_r")).basis
	var to: Vector3 = grasp(0) - grasp(1) if _pointed[0] == LEFT else _model.global_basis * (_pointed[0] as Vector3)
	var share := smoothstep(0.0, 1.0, _pointing)
	var turn := Quaternion().slerp(Quaternion(_lie.y, (hand.inverse() * to).normalized()), share)
	var frame := Basis(turn) * _lie
	(_tool.get_child(0) as Node3D).transform = Transform3D(frame, _grasps[1] + frame.y * lerpf(HELD, _pointed[1], share))
