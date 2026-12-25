## What comes of a blow. This one place decides it, for whoever strikes and whoever is struck, and
## knows nothing of pictures or sounds.
##
## A node that can be struck is in the group "struck" and has `struck(amount, from)`, `middle()`, the
## center of its chest, and `girth()`, its radius. Amounts are in points of health, 100 for a person.
class_name Blows

const GROUP := "struck"
const AXE := 22.0
const SPEAR := 30.0
const THROWN := 60.0
## What bronze adds to any of them, as a factor.
const BRONZE := 1.5
## How far a blow reaches, in meters, and what it costs in stamina.
const REACH := {axe = 2.3, spear = 2.9}
const COST := {axe = 8.0, spear = 7.0}
## Share of a blow that a raised axe or spear holds back, and bare arms.
const HELD := 0.75
const ARMS := 0.30
## Stamina that each point held back costs.
const EFFORT := 0.7
## Share of the harm that stays as a wound, which only time, sleep and bandages close.
const WOUND := 0.5
## Harm from which one staggers, and from which one is thrown down.
const STAGGER := 7.0
const FELL := 30.0


## The outcome of a blow on somebody. `front` is 1 for a blow from straight ahead, -1 for one from
## behind. `state` has `dodging`, `guard`, `armed` and `stamina`.
## Gives `kind` (dodged, blocked, broken or hit), `harm`, `wound`, `stamina` spent, `stun` in seconds, `down`.
static func taken(amount: float, front: float, state: Dictionary) -> Dictionary:
	if state.dodging:
		return {kind = "dodged", harm = 0.0, wound = 0.0, stamina = 0.0, stun = 0.0, down = false}
	var harm := amount
	var kind := "hit"
	var effort := 0.0
	if state.guard and front > 0.35:
		var share := HELD if state.armed else ARMS
		effort = amount * share * EFFORT
		kind = "blocked"
		if effort > state.stamina:
			# Too tired to hold it: the guard gives way.
			share *= 0.5 * state.stamina / effort
			effort = state.stamina
			kind = "broken"
		harm = amount * (1.0 - share)
	var shaken := kind == "broken" or harm >= (STAGGER if kind == "hit" else STAGGER * 2.0)
	var down := harm >= FELL
	return {kind = kind, harm = harm, wound = harm * WOUND, stamina = effort, stun = 1.6 if down else clampf(harm / 28.0, 0.35, 0.9) if shaken else 0.0, down = down}


## Harm of a landing at so many meters per second: none from under two and a half meters.
static func fall(speed: float) -> float:
	return pow(maxf(speed - 7.0, 0.0), 2.0) * 2.2


## The one of `nodes` that a blow with `reach` would meet, or null.
static func aimed(nodes: Array[Node], from: Vector3, forward: Vector3, reach: float) -> Node:
	var best: Node = null
	var near := reach
	for node in nodes:
		var to: Vector3 = node.middle() - from
		var girth: float = node.girth()
		var away := to.length() - girth
		if away < near and (to.normalized().dot(forward) > 0.8 or Geometry3D.get_closest_point_to_segment(node.middle(), from, from + forward * reach).distance_to(node.middle()) < girth):
			near = away
			best = node
	return best


## The first of `nodes` that something flying from `a` to `b` meets, or null.
static func between(nodes: Array[Node], a: Vector3, b: Vector3) -> Node:
	var best: Node = null
	var near := INF
	for node in nodes:
		var middle: Vector3 = node.middle()
		if Geometry3D.get_closest_point_to_segment(middle, a, b).distance_to(middle) < node.girth() + 0.1 and a.distance_to(middle) < near:
			near = a.distance_to(middle)
			best = node
	return best
