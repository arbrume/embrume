## Going around the world: x repeats every `EmbrumeWorld.size().x` meters, with a seam in mid-ocean.
##
## Each machine keeps the places of what can move in the frame of its own player: at the copy nearest
## to them. The player stays within the width of the world. When they leave it, everything in this
## frame moves by one width between two pictures, which then show the same.
class_name Crossing
extends Node

## Nodes of this group are kept at their copy nearest to the player; `cross(by)` is called on
## those of the other when the player passes the seam, to move the places they remember.
const ADRIFT := "adrift"
const CROSSERS := "crossers"

var _player: Player


func setup(player: Player) -> void:
	_player = player


## The copy of a place that is nearest to another.
static func nearest(at: Vector3, to: Vector3) -> Vector3:
	return Vector3(to.x + EmbrumeWorld.gap(to.x, at.x), at.y, at.z)


## The one true place, as it is saved.
static func true_place(at: Vector3) -> Vector3:
	return Vector3(EmbrumeWorld.wrap(at.x), at.y, at.z)


## Before anything else moves in a frame.
func advance() -> void:
	var by := Vector3(EmbrumeWorld.wrap(_player.position.x) - _player.position.x, 0, 0)
	# A little beyond the seam, so that a boat that rolls on it does not jump to and fro.
	if absf(_player.position.x) > EmbrumeWorld.size().x * 0.5 + 2.0:
		pass_seam(by)
	for node: Node3D in get_tree().get_nodes_in_group(ADRIFT):
		var place := nearest(node.global_position, _player.position)
		if absf(place.x - node.global_position.x) > 1.0:
			_move(node, place)


func pass_seam(by: Vector3) -> void:
	get_tree().call_group(CROSSERS, "cross", by)


## The engine is one step ahead of the node of a body, and would lose this step.
func _move(node: Node3D, place: Vector3) -> void:
	var by := place - node.global_position
	if node is not RigidBody3D:
		node.global_position = place
		return
	var body := (node as RigidBody3D).get_rid()
	var ahead: Transform3D = PhysicsServer3D.body_get_state(body, PhysicsServer3D.BODY_STATE_TRANSFORM)
	node.global_position = place
	node.force_update_transform()
	ahead.origin += by
	PhysicsServer3D.body_set_state(body, PhysicsServer3D.BODY_STATE_TRANSFORM, ahead)
