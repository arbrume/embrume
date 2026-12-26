## Moves a body on four legs: picks the gait for the speed, holds each foot where it came down,
## and lets hips, back, neck, ears and tail follow. The shape decides what is measured from the skeleton.
##
## A gait has the speed it goes `upto`, the `beats` at which the feet of `LEGS` land, the `time` of a
## stride and the share `ground` of it that a foot stands, both as [at rest, change per m/s]. They hold
## for the model at its own size; other sizes move alike, slower or faster by the root of their scale.
class_name FourLegs
extends RefCounted

const LEGS: Array[String] = ["hind_l", "fore_l", "hind_r", "fore_r"]
## Below this speed the feet step one by one, only to stay under the body.
const STILL := 0.12
const NUMBERS: Array[String] = ["lift", "crouch", "bob", "sway", "rock", "flex", "narrow", "heel"]


class Foot:
	var hind := false
	var side := 1.0
	var bones: PackedInt32Array = []
	## From each joint to the next, the last to the toe that holds the ground.
	var links: PackedVector3Array = []
	## Place of the first joint in its parent, and of the toe under the body at rest.
	var joint := Vector3.ZERO
	var home := Vector3.ZERO
	var reach := 0.0
	## How far ahead of its home the toe can land, and the share of its way on the ground that is ahead.
	var most := 0.0
	var lead := 0.5
	var phase := 0.0
	var down := true
	## Held off the ground by an action.
	var held := false
	## Where the toe is in the world, the way the foot points, and where it left the ground.
	var place := Vector3.ZERO
	var turn := 0.0
	var from := Vector3.ZERO
	var from_turn := 0.0
	## Progress through the air, now and when it was lifted.
	var air := 0.0
	var began := 0.0
	var heel := 0.0
	var bend := 0.0
	var strain := 0.0
	var tilt := Basis()
	## Where its first joint was last drawn, and how far that has to come down for the next landing.
	var hip := Vector3.ZERO
	var needs := 0.0


## Anything that tells the `height(x, z)` of the ground.
var land: Object
var skeleton: Skeleton3D
var build: Dictionary
var size := 1.0
var feet: Array[Foot] = []
var gait: Dictionary
## Place and yaw of the body, and its speed, as last given.
var at := Vector3.ZERO
var yaw := 0.0
var pace := 0.0

## What the body is asked for, each from 0 to 1: head to the ground, listening, ears laid back,
## tail up, lying down, dead.
var graze := 0.0
var alert := 0.0
var anger := 0.0
var flag := 0.0
var low := 0.0
var fallen := 0.0
## A place in the world that the head turns to, or null.
var look: Variant = null
## What an action adds: see `Bear.ACTS`.
var act := {}

var _bone := {}
var _rest := {}
var _frame := Transform3D()
var _phase := randf()
var _clock := randf() * 100.0
var _going := false
var _velocity := Vector3.ZERO
var _spin := 0.0
var _mix := {}
var _ground := 0.65
var _time := 1.0
var _rise := Vector3.ZERO
var _sink := Vector2.ZERO
var _gaze := Vector2.ZERO
var _wag := Vector2.ZERO
var _wag_speed := Vector2.ZERO
var _toes := Vector3.ZERO
var _middle := Vector3.ZERO
var _long := 1.0
var _soft := {graze = 0.0, alert = 0.0, anger = 0.0, flag = 0.0, low = 0.0}
var _effort := 0.0
var _over := 1.0


func setup(bones: Skeleton3D, how: Dictionary, scale: float, ground: Object) -> void:
	skeleton = bones
	build = how
	size = scale
	land = ground
	gait = how.gaits[0]
	for k in skeleton.get_bone_count():
		_bone[skeleton.get_bone_name(k)] = k
		_rest[skeleton.get_bone_name(k)] = skeleton.get_bone_rest(k).origin
	for leg in LEGS:
		var foot := Foot.new()
		foot.hind = leg.begins_with("hind")
		foot.side = -1.0 if leg.ends_with("l") else 1.0
		var sum: Vector3 = _rest.pelvis if foot.hind else _rest.pelvis + _rest.spine + _rest.chest
		var part := 1
		while _bone.has(leg.left(4) + str(part) + leg.right(2)):
			var name := leg.left(4) + str(part) + leg.right(2)
			foot.bones.append(_bone[name])
			if part == 1:
				foot.joint = _rest[name]
			else:
				foot.links.append(_rest[name])
			sum += _rest[name]
			part += 1
		foot.links.append(how.toe_hind if foot.hind else how.toe_fore)
		foot.home = sum + foot.links[-1]
		for k in foot.links.size() - 1:
			foot.reach += foot.links[k].length()
		var hip_up: float = _girdle_rest(foot).y + foot.joint.y - sum.y - 0.05
		var slide := 0.0 if foot.hind else 0.09
		foot.most = foot.home.z - (_girdle_rest(foot).z + foot.joint.z - sqrt(maxf(pow(foot.reach * 0.98, 2.0) - hip_up * hip_up, 0.01)) - slide + foot.links[-1].z)
		foot.lead = how.lead_hind if foot.hind else how.lead_fore
		feet.append(foot)
	var hip: Vector3 = _rest.pelvis + feet[0].joint
	var shoulder: Vector3 = _rest.pelvis + _rest.spine + _rest.chest + feet[1].joint
	_middle = Vector3(0, (hip.y + shoulder.y) * 0.5, (hip.z + shoulder.z) * 0.5)
	_long = hip.z - shoulder.z
	for what in NUMBERS:
		_mix[what] = gait.get(what, 0.0)


## A trunk hangs and swings with the steps; an action lifts it from the root (`trunk`) or rolls it (`roll_up`).
func _swing_trunk() -> void:
	var going := clampf(pace / sqrt(size), 0.0, 1.5)
	var roll: float = act.get("roll_up", 0.0)
	var lift: float = act.get("trunk", 0.0)
	for k in 4:
		var late := k * 0.55
		var fore := 0.07 * going * sin(2.0 * _phase * TAU - late) + 0.05 * sin(_clock * 0.9 - late)
		var aside := 0.06 * going * sin(_phase * TAU - late) + 0.07 * sin(_clock * 0.53 - late)
		_turn("trunk%d" % (k + 1), _euler(fore + (lift if k == 0 else roll) - _gaze.y * float(k == 0), aside).get_rotation_quaternion())


## Sets all four feet down under the body.
func settle(where: Vector3, way: float) -> void:
	at = where
	yaw = way
	_velocity = Vector3.ZERO
	for foot in feet:
		foot.place = _under(foot, at, yaw, 0.0)
		foot.turn = yaw
		foot.down = true
		foot.held = false
		foot.heel = 0.0
		foot.bend = 0.0
		foot.needs = 0.0
		foot.hip = at + Basis(Vector3.UP, yaw) * ((_girdle_rest(foot) + foot.joint) * size)
	_rise = _slope()


## The place on the ground for a foot when the body stands at `where`.
func _under(foot: Foot, where: Vector3, way: float, ahead: float) -> Vector3:
	var off := foot.home
	off.x *= 1.0 - _mix.narrow
	off.z -= _soft.low * (0.16 if foot.hind else 0.30) * _long
	if not foot.hind and _soft.graze > 0.0:
		off.z -= foot.side * 0.16 * _soft.graze * build.get("straddle", 1.0)
	var p := where + Basis(Vector3.UP, way) * (off * size + Vector3(0, 0, -ahead))
	p.y = land.height(p.x, p.z)
	return p


## Height at the middle, slope along and slope across, of the ground below the four feet.
func _slope() -> Vector3:
	var h := PackedFloat32Array()
	var turned := Basis(Vector3.UP, yaw)
	for foot in feet:
		var p := at + turned * (foot.home * size)
		h.append(land.height(p.x, p.z))
	var wide := (absf(feet[0].home.x) + absf(feet[1].home.x)) * size
	return Vector3((h[0] + h[1] + h[2] + h[3]) * 0.25,
		atan2((h[1] + h[3] - h[0] - h[2]) * 0.5, _long * size),
		atan2((h[2] + h[3] - h[0] - h[1]) * 0.5, wide))


## Moves on by `delta` seconds to a place and a yaw, and poses the skeleton. The node of the body
## stands at `at`, turned by `yaw` and scaled by `size`.
func advance(delta: float, where: Vector3, way: float) -> void:
	if delta <= 0.0:
		return
	if where.distance_to(at) > 1.0 + 25.0 * delta:
		settle(where, way)
	var root := sqrt(size)
	var moved := (where - at) / delta
	moved.y = 0.0
	_velocity = _velocity.lerp(moved, 1.0 - exp(-12.0 * delta))
	_spin = lerpf(_spin, clampf(wrapf(way - yaw, -PI, PI) / delta, -4.0, 4.0), 1.0 - exp(-8.0 * delta))
	at = where
	yaw = way
	pace = _velocity.length()
	_clock += delta
	_ease(delta)
	_stride(delta, pace / root, root)
	_frame = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * size), at)
	_step(delta, pace / root, root)
	_pose(delta, pace / root)


func _ease(delta: float) -> void:
	for what: String in _soft:
		var quick: float = {graze = 1.1, alert = 3.0, anger = 4.0, flag = 5.0, low = 0.7}[what]
		if what == "graze" and graze < _soft.graze:
			quick = 2.6
		_soft[what] = move_toward(_soft[what], get(what), delta * quick)
	_effort = move_toward(_effort, clampf(pace / (5.0 * sqrt(size)), 0.0, 1.0), delta * 0.12)


## Picks the gait, and moves the stride on.
func _stride(delta: float, u: float, root: float) -> void:
	var gaits: Array = build.gaits
	var now := gaits.find(gait)
	# A gait is kept a little beyond its bounds, so that it does not flicker.
	if now + 1 < gaits.size() and u > gait.upto * 1.06:
		gait = gaits[now + 1]
	elif now > 0 and u < gaits[now - 1].upto * 0.92:
		gait = gaits[now - 1]
	for what in NUMBERS:
		_mix[what] = lerpf(_mix[what], gait.get(what, 0.0) * (smoothstep(0.0, 0.7, u) if what != "narrow" else 1.0), 1.0 - exp(-5.0 * delta))
	_time = maxf(gait.time[0] + gait.time[1] * u, 0.3) * root
	var share := clampf(gait.ground[0] + gait.ground[1] * u, 0.16, 0.8)
	# No leg reaches further than `sweep`: at speed a foot stands for less of the stride, else strides are shorter.
	var way := pace * _time * share
	if way > build.sweep * size:
		share *= maxf(build.sweep * size / way, 0.82 if gait.get("rock", 0.0) == 0.0 else 0.0)
		_time = minf(_time, build.sweep * size / (pace * share))
	_ground = lerpf(_ground, share, 1.0 - exp(-8.0 * delta))
	var going := u > STILL
	if going and not _going:
		# The foot that is furthest behind goes first.
		var first := 0
		var least := INF
		for k in 4:
			var off := (feet[k].place - _under(feet[k], at, yaw, 0.0)).dot(Basis(Vector3.UP, yaw) * Vector3.FORWARD)
			if feet[k].down and off < least and feet[k].hind:
				least = off
				first = k
		_phase = _ground - 0.02 + gait.beats[first]
		for k in 4:
			feet[k].phase = _phase - gait.beats[k]
	_going = going
	if not going:
		return
	_phase = fposmod(_phase + delta / _time, 1.0)
	for k in 4:
		var foot := feet[k]
		# After a change of gait, each foot drifts to its new beat, and never goes back.
		var on := delta / _time
		var late := wrapf(_phase - gait.beats[k] - foot.phase - on, -0.5, 0.5)
		foot.phase = fposmod(foot.phase + maxf(on + late * minf(delta * 5.0 / root, 1.0), on * 0.4), 1.0)


func _lift(foot: Foot, began: float) -> void:
	foot.down = false
	foot.from = foot.place
	foot.from_turn = foot.turn
	foot.began = began
	foot.air = began


func _step(delta: float, u: float, root: float) -> void:
	var lifted := 0
	for foot in feet:
		lifted += int(not foot.down)
	for k in 4:
		var foot := feet[k]
		if _hold(foot, delta):
			continue
		var t := foot.phase
		var share := _ground
		var flight := (1.0 - share) * _time
		if _going:
			if foot.down:
				var s := (t - share) / (1.0 - share)
				if s >= 0.0 and s < 0.5:
					_lift(foot, s)
			else:
				foot.air = maxf(foot.air, (t - share) / (1.0 - share)) if t >= share else 1.0
				if foot.air >= 1.0 and t > share * 0.6 and t < share:
					# Too late to stand: on to the next step.
					foot.phase = share
					_lift(foot, 0.0)
		else:
			flight = 0.42 * root
			if not foot.down:
				foot.air += delta / flight
			elif lifted == 0 and fallen <= 0.0:
				var home := _under(foot, at, yaw, 0.0)
				if Vector2(home.x - foot.place.x, home.z - foot.place.z).length() > 0.085 * size or absf(wrapf(yaw - foot.turn, -PI, PI)) > 0.35:
					_lift(foot, 0.0)
					lifted += 1
		if foot.down:
			var late := clampf((t / share - 0.62) / 0.38, 0.0, 1.0) if _going else 0.0
			foot.heel = lerpf(foot.heel, _mix.heel * late * late, 1.0 - exp(-25.0 * delta))
			foot.bend = lerpf(foot.bend, 0.0, 1.0 - exp(-25.0 * delta))
			continue
		var left := (1.0 - minf(foot.air, 1.0)) * flight
		var ahead := 0.0
		var stand := 0.0
		if _going:
			stand = share * _time * foot.lead
			ahead = minf(pace * stand, foot.most * size)
		var turn := yaw + clampf(_spin * (left + stand), -0.9, 0.9)
		var on := at + _velocity.rotated(Vector3.UP, clampf(_spin * left * 0.5, -0.5, 0.5)) * left
		var to := _within(foot, _under(foot, on, turn, ahead), turn, left)
		if foot.air >= 1.0 and (foot.strain < 1.002 or not _going):
			foot.needs = 0.0
			foot.down = true
			foot.place = to
			foot.turn = turn
			foot.tilt = _lean(to)
			continue
		# A foot that cannot reach the ground yet waits for the body to come down.
		var s := (minf(foot.air, 1.0) - foot.began) / maxf(1.0 - foot.began, 0.01)
		var e := smoothstep(0.0, 1.0, s)
		var arc := sin(PI * pow(s, 0.8))
		var height: float = maxf(_mix.lift, 0.07) * size * (1.0 if _going else 0.6)
		foot.place = foot.from.lerp(to, e)
		foot.place.y = maxf(foot.place.y, land.height(foot.place.x, foot.place.z)) + arc * height
		foot.turn = lerp_angle(foot.from_turn, turn, e)
		foot.bend = arc * clampf(height / (0.13 * size), 0.3, 1.0)
		foot.heel = lerpf(foot.heel, 0.75 * foot.bend if s < 0.6 else -0.12, 1.0 - exp(-18.0 / root * delta))


## Brings a landing within reach of where the hip will be, and asks the body to come down if it must.
func _within(foot: Foot, to: Vector3, turn: float, left: float) -> Vector3:
	var hip := foot.hip + _velocity * left
	var most := foot.reach * size * 0.97
	var off := to - Basis(Vector3.UP, turn) * foot.links[-1] * size - hip
	var flat := Vector2(off.x, off.z)
	var slide := 0.0 if foot.hind else 0.08 * size
	var allowed := sqrt(maxf(most * most - off.y * off.y, most * most * 0.12)) + slide
	if flat.length() > allowed:
		var back := flat * (1.0 - allowed / flat.length())
		to -= Vector3(back.x, 0, back.y)
		to.y = land.height(to.x, to.z)
		flat -= back
	var far := maxf(flat.length() - slide, 0.0)
	foot.needs = maxf(-off.y - sqrt(maxf(most * most - far * far, 0.0)), 0.0) / size if left < 0.25 * sqrt(size) else 0.0
	return to


## How a foot lies on the ground at a place, against the yaw of the foot.
func _lean(p: Vector3) -> Basis:
	var d := 0.12 * size
	var up := Vector3(land.height(p.x - d, p.z) - land.height(p.x + d, p.z), 2.0 * d, land.height(p.x, p.z - d) - land.height(p.x, p.z + d)).normalized()
	return Basis(Quaternion(Vector3.UP, up))


## A foot that an action, or death, takes off the ground; it comes down again by itself.
func _hold(foot: Foot, delta: float) -> bool:
	var side := "l" if foot.side < 0.0 else "r"
	var weight := fallen
	if not foot.hind:
		weight = maxf(weight, maxf(smoothstep(0.05, 0.3, act.get("rise", 0.0)), act.get("paw_" + side + "w", 0.0)))
	if weight <= 0.02:
		if foot.held:
			foot.held = false
			_lift(foot, 0.0)
			foot.air = 0.35
			foot.began = 0.35
			foot.phase = _ground + (1.0 - _ground) * 0.35
		return false
	if not foot.held:
		foot.held = true
		foot.down = false
		foot.from = foot.place
	foot.bend = lerpf(foot.bend, 0.35, 1.0 - exp(-8.0 * delta))
	foot.heel = lerpf(foot.heel, 0.5 if fallen > 0.0 else act.get("wrist", 0.4), 1.0 - exp(-10.0 * delta))
	return true


## The place of a held toe, in the space of the model.
func _held(foot: Foot, girdle: Transform3D) -> Vector3:
	var start := _frame.affine_inverse() * foot.from
	if fallen > 0.0:
		var limp := foot.joint + (foot.home - _girdle_rest(foot) - foot.joint) * Vector3(1.0, 0.86, 0.9)
		# The legs on top hang down to the ground.
		limp += Vector3(0.10 * _over * float(foot.side * _over < 0.0), 0, 0.10 if foot.hind else -0.12) * _long
		return start.lerp(girdle * limp, smoothstep(0.05, 0.75, fallen))
	var side := "l" if foot.side < 0.0 else "r"
	var weight: float = act.get("paw_" + side + "w", 0.0)
	var rise := smoothstep(0.05, 0.3, act.get("rise", 0.0))
	var hang := foot.joint + Vector3(-0.03 * foot.side, -0.62, -0.42) * foot.reach
	var reach: Vector3 = act.get("paw_" + side, Vector3.ZERO)
	reach.x *= foot.side
	var goal := start.lerp(girdle * hang, rise)
	return goal.lerp(girdle * (foot.joint + reach * foot.reach), smoothstep(0.0, 1.0, weight))


func _girdle_rest(foot: Foot) -> Vector3:
	return _rest.pelvis if foot.hind else _rest.pelvis + _rest.spine + _rest.chest


func _turn(bone: String, turned: Quaternion) -> void:
	if _bone.has(bone):
		skeleton.set_bone_pose_rotation(_bone[bone], turned)


static func _euler(pitch: float, way := 0.0, roll := 0.0) -> Basis:
	return Basis.from_euler(Vector3(pitch, way, roll))


## Places body, back and head for this moment, then the legs between hips and feet.
func _pose(delta: float, u: float) -> void:
	var soft := 1.0 - exp(-9.0 * delta)
	var ground := _slope()
	_rise.x = lerpf(_rise.x, ground.x, 1.0 - exp(-14.0 * delta)) if absf(_rise.x - ground.x) < 1.5 * size else ground.x
	_rise.y = lerpf(_rise.y, clampf(ground.y, -0.6, 0.6), soft)
	_rise.z = lerpf(_rise.z, clampf(ground.z, -0.5, 0.5), soft)
	var p := _phase * TAU
	var walk: float = _mix.sway
	var rock: float = _mix.rock
	var flex: float = _mix.flex * cos(p - 0.95 * TAU)
	var rise: float = act.get("rise", 0.0)
	var breath := sin(_clock * lerpf(1.9, 9.0, _effort)) * lerpf(0.0025, 0.007, _effort)
	# Weight goes from side to side now and then while standing.
	var rest := (1.0 - smoothstep(0.0, 0.5, u)) * (1.0 - fallen)
	var shift := sin(_clock * 0.23) * sin(_clock * 0.11 + 1.0) * rest
	var gallops := rock > 0.01
	var bob: float = _mix.bob * (sin(p - 0.18 * TAU) if gallops else -cos(2.0 * (p - gait.get("bob_at", 0.22) * TAU)))
	var lean := clampf(_spin * pace / 9.81, -0.35, 0.35) * 0.55
	var sway := -walk * cos(p - 0.31 * TAU)
	var up := _rise.x - at.y
	var body := Transform3D(Basis(), Vector3(0, up / size, 0))
	var pitch: float = _rise.y * 0.92 + rock * cos(p - 0.2 * TAU) + act.get("pitch", 0.0)
	var roll: float = _rise.z * 0.35 + lean - sway * 1.1 + shift * 0.03 + act.get("roll", 0.0)
	var height: float = -_mix.crouch - _soft.low * build.lie + bob + breath + act.get("height", 0.0)
	var stoop: float = build.stoop * _soft.graze
	height -= (_sink.x + _sink.y + stoop) * 0.5
	pitch += (_sink.x - _sink.y - stoop) / _long
	var place := _middle + Vector3(sway + shift * 0.02 + act.get("aside", 0.0), height, -act.get("forward", 0.0))
	body *= Transform3D(_euler(pitch, act.get("twist", 0.0), roll), place) * Transform3D(Basis(), -_middle)
	if rise > 0.0:
		body = _reared(body, rise)
	if fallen > 0.0:
		body = _laid(body)
	var bend: float = clampf(_spin * 0.30, -0.42, 0.42) + act.get("curl", 0.0)
	var pelvis_turn := _euler(0.45 * flex, -walk * 0.9 * cos(p) - bend * 0.5, 0.0)
	var spine_turn := _euler(-0.55 * flex + breath + act.get("arch", 0.0), bend * 0.55 + walk * 0.6 * cos(p))
	var chest_turn := _euler(-0.35 * flex + 0.45 * act.get("arch", 0.0), bend * 0.65 - walk * 0.9 * cos(p - 0.25 * TAU), 0.0)
	var pelvis := body * Transform3D(pelvis_turn, _rest.pelvis)
	var spine := pelvis * Transform3D(spine_turn, _rest.spine)
	var chest := spine * Transform3D(chest_turn, _rest.chest)
	skeleton.set_bone_pose_position(_bone.pelvis, pelvis.origin)
	_turn("pelvis", pelvis.basis.get_rotation_quaternion())
	_turn("spine", spine_turn.get_rotation_quaternion())
	_turn("chest", chest_turn.get_rotation_quaternion())
	var sink := Vector2.ZERO
	for foot in feet:
		var needs := maxf(_leg(foot, pelvis if foot.hind else chest), foot.needs if not foot.held else 0.0)
		if foot.hind:
			sink.x = maxf(sink.x, needs)
		else:
			sink.y = maxf(sink.y, needs)
	# The body comes down where a foot would be out of reach, and rises slowly after.
	for axis in 2:
		var want := clampf(_sink[axis] + sink[axis] if sink[axis] > 0.0 else 0.0, 0.0, 0.16)
		_sink[axis] = lerpf(_sink[axis], want, 1.0 - exp(-(22.0 if want > _sink[axis] else 3.0) * delta))
	_head(delta, u, chest, pitch, bend)


## Up on the hind legs: the hips come over the feet and the back turns upright about them.
func _reared(body: Transform3D, rise: float) -> Transform3D:
	var hip: Vector3 = _rest.pelvis + feet[0].joint * Vector3(0, 1, 1)
	var over := Vector3(0, build.get("tiptoe", 0.05), feet[0].home.z - hip.z - 0.02) * rise
	var turned := Transform3D(_euler(rise * build.get("upright", 1.2)), hip + over) * Transform3D(Basis(), -hip)
	return body * turned


## Down on the side, legs and neck slack.
func _laid(body: Transform3D) -> Transform3D:
	var roll := smoothstep(0.15, 1.0, fallen)
	var drop := smoothstep(0.0, 0.8, fallen * fallen)
	var slope := Basis(Vector3.RIGHT, _rise.y) * Basis(Vector3.BACK, _rise.z)
	var middle := Vector3(0, (_rise.x - at.y) / size, 0) + slope * Vector3(_middle.x, lerpf(_middle.y, build.girth, drop), _middle.z)
	var laid := Transform3D(slope * Basis(Vector3.BACK, 1.5 * roll * _over), middle) * Transform3D(Basis(), -_middle * Vector3(1, 0.95, 1))
	return Transform3D(body.basis.orthonormalized().slerp(laid.basis.orthonormalized(), smoothstep(0.0, 0.3, fallen)), body.origin.lerp(laid.origin, smoothstep(0.0, 0.3, fallen)))


## Falls to the left or the right.
func topple(side: float) -> void:
	_over = signf(side) if side != 0.0 else 1.0


## Bends a leg so that its toe comes to its place. Tells by how much the hip is too high for that.
func _leg(foot: Foot, girdle: Transform3D) -> float:
	var toe := _held(foot, girdle) if foot.held else _frame.affine_inverse() * foot.place
	var turned := girdle.basis if foot.held else Basis(Vector3.UP, wrapf(foot.turn - yaw, -PI, PI))
	if foot.held:
		foot.place = _frame * toe
	elif foot.down:
		turned = Basis(Vector3.UP, -yaw) * foot.tilt * Basis(Vector3.UP, foot.turn)
	var flat := turned
	turned = flat * _euler(-foot.heel)
	var count := foot.bones.size()
	var ankle := toe - turned * foot.links[count - 1]
	# The shoulder blade slides along the ribs, the hip hardly moves.
	var joint := foot.joint
	var back := girdle.affine_inverse()
	var aim := back * ankle
	if not foot.hind:
		joint.z += clampf((aim.z - joint.z) * 0.30, -0.10, 0.10)
	if foot.down and _going:
		# A leg that is too short for its foot rolls it onto the toe, before the toe has to leave.
		var hip_at := girdle * joint
		var heel := foot.heel
		while heel < 1.25 and hip_at.distance_to(ankle) > foot.reach * 0.985:
			heel += 0.08
			turned = flat * _euler(-heel)
			ankle = toe - turned * foot.links[count - 1]
		foot.heel = heel
		aim = back * ankle
	skeleton.set_bone_pose_position(foot.bones[0], joint)
	foot.hip = _frame * (girdle * foot.joint)
	var way := aim - joint
	var far := way.length()
	var u := foot.links[0]
	var w := foot.links[1]
	var fold := 0.0
	var needs := 0.0
	if count == 4:
		var lower := foot.links[2]
		var straight := (u + w + lower).length()
		var bend: float = build.fold_hind if foot.hind else build.fold_fore
		fold = clampf(build.spring_hind * (1.0 - far / straight), -0.30, 1.1) if foot.hind else 0.0
		fold += bend * foot.bend
		for tries in 4:
			w = foot.links[1] + _euler(fold) * lower
			if u.length() + w.length() > far * 1.002:
				break
			fold *= 0.5 if tries < 3 else 0.0
	var most := (u.length() + w.length()) * 0.998
	foot.strain = far / most
	if far > most:
		if foot.down:
			var off := Vector2(way.x, way.z).length()
			needs = maxf(-way.y - sqrt(maxf(most * most - off * off, 0.0)), 0.0)
			if _going and far > most * 1.004:
				if foot.phase > _ground * 0.35:
					foot.phase = _ground
					_lift(foot, 0.0)
				else:
					foot.down = false
					foot.air = 1.0
		way *= most / far
		far = most
	# The angle at the middle joint that makes the leg as long as the way.
	var a := Vector2(u.y, u.z)
	var b := Vector2(w.y, w.z)
	var cosine := clampf((far * far - u.length_squared() - w.length_squared() - 2.0 * u.x * w.x) / (2.0 * a.length() * b.length()), -0.999, 0.9999)
	var knee: float = acos(cosine) * (-1.0 if foot.hind else 1.0) - a.angle_to(b)
	var chain := u + _euler(knee) * w
	var swing := _euler(Vector2(chain.y, chain.z).angle_to(Vector2(way.y, way.z)))
	var hip := Basis(Quaternion((swing * chain).normalized(), way.normalized())) * swing
	skeleton.set_bone_pose_rotation(foot.bones[0], hip.get_rotation_quaternion())
	skeleton.set_bone_pose_rotation(foot.bones[1], Quaternion(Vector3.RIGHT, knee))
	var above := girdle.basis * hip * _euler(knee)
	if count == 4:
		skeleton.set_bone_pose_rotation(foot.bones[2], Quaternion(Vector3.RIGHT, fold))
		above *= _euler(fold)
	skeleton.set_bone_pose_rotation(foot.bones[count - 1], (above.orthonormalized().inverse() * turned.orthonormalized()).get_rotation_quaternion())
	return needs


func _head(delta: float, u: float, chest: Transform3D, pitch: float, bend: float) -> void:
	var neck: Dictionary = build.neck
	var fast := clampf(u / 7.0, 0.0, 1.0)
	var graze_now := smoothstep(0.0, 1.0, _soft.graze)
	var listen: float = _soft.alert * (1.0 - fast)
	# The head goes ahead into the turn, or to what it looks at.
	var want := Vector2(bend * 0.8, 0.0)
	if fallen <= 0.0:
		if look != null:
			var eye: Vector3 = chest * (_rest.neck1 + _rest.neck2 + _rest.head)
			var to: Vector3 = _frame.affine_inverse() * look - eye
			want = Vector2(clampf(atan2(-to.x, -to.z), -1.7, 1.7), clampf(atan2(to.y, Vector2(to.x, to.z).length()), -0.7, 0.6))
		else:
			want += Vector2(sin(_clock * 0.31) * sin(_clock * 0.13), 0.15 * sin(_clock * 0.17)) * lerpf(0.35, 0.8, listen) * (1.0 - graze_now) * (1.0 - fast)
	want += Vector2(act.get("head_yaw", 0.0), act.get("head_pitch", 0.0))
	_gaze = _gaze.lerp(want, 1.0 - exp(-(6.0 if look != null else 3.0) * delta))
	var nod: float = _mix.get("sway", 0.0) * build.nod * sin(2.0 * _phase * TAU + 0.6) + act.get("nod", 0.0)
	# The neck gives way to what the back does, so that the head keeps level.
	var level: float = -pitch * 0.62
	var p1: float = neck.rest[0] + neck.alert[0] * listen + neck.run[0] * fast + level * 0.6 + nod + _gaze.y * 0.3 - fallen * 0.45
	var p2: float = neck.rest[1] + neck.alert[1] * listen + neck.run[1] * fast + level * 0.4 - nod * 0.4 + _gaze.y * 0.3
	var p3: float = neck.rest[2] + neck.alert[2] * listen + neck.run[2] * fast - nod * 0.6 + _gaze.y * 0.4
	var turn := _gaze.x * (1.0 - graze_now)
	var first := _euler(p1 + act.get("neck", 0.0), turn * 0.32).get_rotation_quaternion()
	var second := _euler(p2 + act.get("neck", 0.0) * 0.6, turn * 0.33).get_rotation_quaternion()
	var third := _euler(p3 + act.get("muzzle", 0.0), turn * 0.35, act.get("head_roll", 0.0)).get_rotation_quaternion()
	if graze_now > 0.0:
		_graze(chest, graze_now, first, second, third)
	else:
		_turn("neck1", first)
		_turn("neck2", second)
		_turn("head", third)
	for side in ["_l", "_r"]:
		var out := 1.0 if side == "_l" else -1.0
		var flick := pow(maxf(sin(_clock * 1.7 + (2.0 if side == "_l" else 0.0)), 0.0), 24.0) * (1.0 - fallen)
		var hear: float = sin(_clock * 0.43 + out) * 0.25 * _soft.alert
		var back: float = maxf(_soft.anger, 0.45 * fast)
		_turn("ear" + side, _euler(-0.25 * back, out * (0.45 * listen - 0.7 * flick + hear - 0.9 * back)).get_rotation_quaternion())
	_turn("jaw", _euler(build.get("bite", 0.0) - act.get("jaw", 0.0) - 0.08 * graze_now * maxf(sin(_clock * 7.0), 0.0)).get_rotation_quaternion())
	if _bone.has("trunk1"):
		_swing_trunk()
	# The tail lags behind what the hips do.
	var pull := Vector2(build.tail * _soft.flag + 0.5 * pow(maxf(sin(_clock * 2.3), 0.0), 30.0) + 0.6 * _mix.bob * sin(2.0 * _phase * TAU),
		-_spin * 0.12 + 0.35 * sin(_clock * 9.0) * float(sin(_clock * 0.71) > 0.93) * (1.0 - fallen))
	_wag_speed += ((pull - _wag) * 90.0 - _wag_speed * 11.0) * minf(delta, 0.03)
	_wag += _wag_speed * minf(delta, 0.03)
	_turn("tail", _euler(_wag.x, _wag.y).get_rotation_quaternion())


## Bends the neck so that the mouth comes to the ground ahead, wherever that is.
func _graze(chest: Transform3D, share: float, first: Quaternion, second: Quaternion, third: Quaternion) -> void:
	var wander := sin(_clock * 0.37) * 0.16 + sin(_clock * 0.9) * 0.05
	var spot := Vector3(wander * _long, 0, feet[1].home.z - build.crop)
	var world := _frame * spot
	spot.y = (land.height(world.x, world.z) - at.y) / size + 0.02 + 0.015 * maxf(sin(_clock * 3.1), 0.0)
	spot.y += act.get("lick", 0.0)
	var face := _euler(build.face + 0.05 * sin(_clock * 3.1), wander)
	var aim: Vector3 = chest.affine_inverse() * (spot - face * build.mouth) - _rest.neck1
	var u: Vector3 = _rest.neck2
	var w: Vector3 = _rest.head
	var far := minf(aim.length(), (u.length() + w.length()) * 0.998)
	var a := Vector2(u.y, u.z)
	var b := Vector2(w.y, w.z)
	var cosine := clampf((far * far - u.length_squared() - w.length_squared()) / (2.0 * a.length() * b.length()), -1.0, 1.0)
	# The neck arches: its middle stays above the line from chest to head.
	var fold := -acos(cosine) - a.angle_to(b)
	var chain := u + _euler(fold) * w
	var swing := _euler(Vector2(chain.y, chain.z).angle_to(Vector2(aim.y, aim.z)))
	var base := Basis(Quaternion((swing * chain).normalized(), aim.normalized())) * swing
	var head := (chest.basis.orthonormalized() * base * _euler(fold)).inverse() * face
	_turn("neck1", first.slerp(base.get_rotation_quaternion(), share))
	_turn("neck2", second.slerp(Quaternion(Vector3.RIGHT, fold), share))
	_turn("head", third.slerp(head.orthonormalized().get_rotation_quaternion(), share))


## Where the toe of a foot is drawn, in the world: for measuring how well it holds.
func drawn(k: int) -> Vector3:
	var foot := feet[k]
	return skeleton.global_transform * skeleton.get_bone_global_pose(foot.bones[-1]) * foot.links[-1]


## Whether a foot stands on the ground.
func stands(k: int) -> bool:
	return feet[k].down
