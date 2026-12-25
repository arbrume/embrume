## How the castaway bears what weighs on the body: arms close in the cold, an arm before the face
## in a storm, bent under a load, hands out of the water. Only for the eye: no rule depends on it.
class_name Bearing
extends RefCounted

## Points of warmth at which the arms close in, and are closed.
const COLD := [35.0, 15.0]
## Kilograms that begin to bend the back, and that bend it most.
const LOAD := [28.0, 55.0]
## How far the body leans at most into a storm and under a load, in radians.
const INTO := 0.32
const UNDER := 0.14
## Who goes faster than this needs the arms, in meters per second.
const FAST := 2.6


static func show(player: Player) -> void:
	var body := player.body
	var pace := Vector2(player.velocity.x, player.velocity.z).length()
	var against := clampf(player.storm.against(player.velocity) * 1.4, 0.0, 1.0) if pace > 0.3 else 0.0
	var cold := smoothstep(COLD[0], COLD[1], player.warmth)
	var burden := smoothstep(LOAD[0], LOAD[1], player.weight())
	body.lean(INTO * against + UNDER * burden)
	var calm := 1.0 - smoothstep(FAST - 0.6, FAST, pace)
	if player.fighting.guard or not player.on_ground():
		body.bear("", 0.0)
	elif player.wading() > 0.45:
		body.bear("wade", smoothstep(0.45, 0.8, player.wading()))
	elif against > 0.2:
		body.bear("storm", smoothstep(0.2, 0.5, against))
	elif cold > 0.0 and cold >= burden:
		body.bear("cold", cold * calm)
	else:
		body.bear("load", burden * calm)
