## Boats that touch: each hull is a rounded bar along its keel, and overlapping ones push each other away.
class_name Contacts

## Stiffness and damping per kilogram of the lighter boat, and the share of the slip that rubbing stops.
const SPRING := 30.0
const DAMP := 10.0
const RUB := 0.6


## Half the straight part of a hull and its half width, in meters.
static func bar(boat: Boat) -> Vector2:
	var k: Dictionary = Boat.KINDS[boat.kind]
	return Vector2((k.length - k.beam) * 0.5, k.beam * 0.5)


## Where another boat touches this one and with what force; empty when they are apart. Both ends work
## it out from the same places, so that the forces are equal and opposite, also across the seam.
static func between(one: Boat, other: Boat) -> Dictionary:
	var there := Crossing.nearest(other.global_position, one.global_position)
	var a := bar(one)
	var b := bar(other)
	if one.global_position.distance_to(there) > a.x + a.y + b.x + b.y or absf(there.y - one.global_position.y) > 2.0:
		return {}
	var here := Vector2(one.global_position.x, one.global_position.z)
	var off := Vector2(there.x, there.z) - here
	var along := Vector2(one.global_basis.z.x, one.global_basis.z.z).normalized() * a.x
	var beside := Vector2(other.global_basis.z.x, other.global_basis.z.z).normalized() * b.x
	var pair := Geometry2D.get_closest_points_between_segments(-along, along, off - beside, off + beside)
	var way := pair[0] - pair[1]
	var deep := a.y + b.y - way.length()
	if deep <= 0.0:
		return {}
	var out := way.normalized() if way.length() > 0.01 else -off.normalized() if off.length() > 0.01 else Vector2.RIGHT
	var at := pair[1] + out * (b.y - deep * 0.5)
	var arm := Vector3(at.x, 0.3, at.y)
	var slip := _speed(one, arm) - _speed(other, arm - (there - one.global_position))
	var mass := minf(one.mass, other.mass)
	var apart := slip.dot(out)
	var push := maxf(deep * SPRING - apart * DAMP, 0.0) * mass
	var rub := -(slip - out * apart) * RUB * mass
	return {arm = arm, force = Vector3(out.x * push + rub.x, 0, out.y * push + rub.y), deep = deep}


static func _speed(boat: Boat, arm: Vector3) -> Vector2:
	var v := boat.linear_velocity + boat.angular_velocity.cross(arm)
	return Vector2(v.x, v.z)
