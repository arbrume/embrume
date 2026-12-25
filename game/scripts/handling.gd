## What the castaway handles aboard: the paddle, the steering oar, the rope that hoists the sail.
##
## The paddle and the rope follow the hands, the right hand follows the oar.
class_name Handling
extends Node3D

## Of each boat that is steered with an oar, seen from the boat with the rudder amidships:
## where the hand holds it, what it turns about, and the end of its blade.
const OARS := {
	raft = [Vector3(0.42, 1.22, 1.02), Vector3(0.55, 0.62, 1.95), Vector3(0.75, -0.45, 3.5)],
	karve = [Vector3(0.40, 0.92, 2.18), Vector3(0.62, 0.98, 3.35), Vector3(0.80, -0.35, 4.9)],
}
## Turning of the oar with the rudder hard over, in radians.
const OVER := 0.22

var _body: Character
var _paddle := MeshInstance3D.new()
var _oar := MeshInstance3D.new()
var _rope := MeshInstance3D.new()
var _cut: Material
var _holds := Vector2i.ZERO
var _aboard := ""


func setup(body: Character, cut: Material, cord: Material) -> void:
	_body = body
	_cut = cut
	_paddle.mesh = Kit.new().pole(Vector3.ZERO, Vector3(0, -1.0, 0), 0.016, cut, null, 1.0).board(Vector3(0, -0.95, 0), Vector3(0, -1.45, 0), Vector2(0.15, 0.022), Vector3.BACK, cut).mesh()
	_rope.mesh = Shapes.rod(1.0, 0.012)
	_rope.material_override = cord
	for part: MeshInstance3D in [_paddle, _oar, _rope]:
		part.top_level = true
		part.visible = false
		add_child(part)


## After the body has moved. `boat` is null ashore; `seen` is false when one looks through the
## eyes of the castaway: only shadows stay of what the hands move.
func follow(boat: Boat, seen: bool) -> void:
	_body.free_hand()
	_paddle.visible = boat != null and boat.paddle != 0.0
	_rope.visible = boat != null and boat.hauling
	_oar.visible = boat != null and OARS.has(boat.kind)
	var both := _paddle.visible or _rope.visible
	var holds := Vector2i(int(both or _oar.visible), int(both))
	if holds != _holds:
		_holds = holds
		_body.clench(holds.x == 1, holds.y == 1)
	if boat == null and _aboard != "" or boat and boat.kind != _aboard:
		_aboard = boat.kind if boat else ""
		if _aboard == "dugout":
			_body.narrow(0.4, 0.11)
		else:
			_body.narrow()
	if boat == null:
		return
	for part: MeshInstance3D in [_paddle, _rope]:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if seen else GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	var left := _body.grasp(0)
	var right := _body.grasp(1)
	if _paddle.visible:
		# The stroke is on the side of the lower hand.
		var top := left if left.y > right.y else right
		var low := right if left.y > right.y else left
		var up := (top - low).normalized()
		_paddle.global_transform = Transform3D(_along(up, boat.global_basis.z), top + up * 0.04)
	if _rope.visible:
		var high := left if left.y > right.y else right
		var masthead := boat.global_transform * Vector3(0, Boat.KINDS[boat.kind].mast * 0.96, -0.2)
		var up := (masthead - high).normalized()
		_rope.global_transform = Transform3D(_along(up, boat.global_basis.x).scaled_local(Vector3(1, masthead.distance_to(high), 1)), (masthead + high) * 0.5)
	if _oar.visible:
		_steer(boat, not _paddle.visible and not _rope.visible)


func _steer(boat: Boat, held: bool) -> void:
	var at: Array = OARS[boat.kind]
	if _oar.get_meta("kind", "") != boat.kind:
		_oar.set_meta("kind", boat.kind)
		var from: Vector3 = at[0] - at[1]
		var to: Vector3 = at[2] - at[1]
		_oar.mesh = Kit.new().pole(from * 1.12, to, 0.024, _cut, null, 1.0).board(to * 0.72, to * 1.02, Vector2(0.20, 0.028), Vector3.RIGHT, _cut).mesh()
	# The blade goes to the side to which the boat turns, the grip to the other.
	var turned := Transform3D(Basis(Vector3.UP, boat.rudder * OVER), at[1])
	_oar.global_transform = boat.global_transform.orthonormalized() * turned
	if held:
		_body.take_hold(_oar.global_transform * ((at[0] as Vector3) - (at[1] as Vector3)))


static func _along(up: Vector3, near: Vector3) -> Basis:
	var side := up.cross(near).normalized()
	return Basis(side, up, side.cross(up))
