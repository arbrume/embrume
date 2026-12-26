## What the sea and the wind do to a boat: a sail carried too long tears, steep seas and rocks open
## the hull, which leaks; an anchor holds her out of harm.
class_name Seaworthy

## Apparent wind that a full sail stands, in m/s. Half a sail stands 1.4 times as much.
const STANDS := {"raft": 13.0, "karve": 15.0}
## Share of a sail lost each second under twice the load it stands.
const TEARS := 0.025
## Share of a hull lost each second in the steepest seas at full speed, by boat.
const POUNDS := {"raft": 0.0022, "dugout": 0.0042, "karve": 0.0028}
## Depth in meters down to which the anchor finds the ground.
const DEEPEST := 25.0
## Harm that nobody aboard sees to stops here: a boat left alone is never lost.
const ALONE := 0.7


## Harm in some seconds to a hull in waves of a height, at a share of her full speed.
static func pounding(kind: String, waves: float, pace: float, held: bool, tarred := false) -> float:
	return (Fitting.TARRED if tarred else 1.0) * POUNDS[kind] * smoothstep(1.8, 4.8, waves) * (0.25 + 0.9 * clampf(pace, 0.0, 1.0)) * (0.25 if held else 1.0)


## Harm of striking the ground: hardness is 1 for rock, near 0 for sand.
static func grounding(speed: float, hardness: float) -> float:
	return minf(pow(maxf(speed - 0.9, 0.0), 2.0) * 0.07 * hardness, 0.5)


static func tearing(kind: String, sail: float, wind: float, strong := false) -> float:
	return maxf(sail * pow(wind / (STANDS[kind] * (Fitting.STRONG if strong else 1.0)), 2.0) - 1.0, 0.0) * TEARS


## Water that comes in, in kilograms per second; the crew bails nine.
static func leak(kind: String, hull: float, tarred := false) -> float:
	return 0.0 if kind == "raft" or hull < 0.12 else (Fitting.TIGHT if tarred else 1.0) * 42.0 * pow(hull, 1.6)


## Hardness of the ground under water: rock where it is steep, pebbles on open coasts, else sand.
static func hardness(land: Landscape, at: Vector3) -> float:
	var steep := land._slope(at)
	return 1.0 if steep > 0.12 else 0.4 if land._fractal(Vector2(at.x, at.z) / 420.0) + steep * 1.5 > 0.56 else 0.05


## A stronger and a weaker wind in turn, the more so the more it storms.
static func gust(wind: float, time: float) -> float:
	return 1.0 + 0.30 * Storm.strength(wind) * (sin(time * 0.9) * 0.6 + sin(time * 2.3 + 1.0) * 0.4)


## The work of wind, waves and ground on a boat in one step.
static func work(boat: Boat, wet: float, delta: float) -> void:
	var k: Dictionary = Boat.KINDS[boat.kind]
	var land := boat.landscape
	var at := boat.global_position
	var depth := land.depth(at.x, at.z)
	var speed := Vector2(boat.linear_velocity.x, boat.linear_velocity.z).length()
	if k.sail > 0.0 and boat.sail > 0.0:
		var more := tearing(boat.kind, boat.sail, boat.apparent_wind().length() * gust(boat.sky.wind.length(), boat.time), boat.fits.has("storm_sail")) * delta
		if more > 0.0 and boat.tear < 1.0:
			if boat.tear <= 0.0:
				boat.said.emit("The sail begins to tear: lower it with F.")
			if int(boat.tear * 4.0) < int((boat.tear + more) * 4.0) and boat.crewed():
				land.sounds.tear()
			boat.tear = minf(boat.tear + more, 1.0)
	var most := 1.0 if boat.crewed() else maxf(ALONE, boat.hull)
	var waves := minf(land.sea.significant_height(), maxf(depth, 0.0) * 0.6)
	var harm := pounding(boat.kind, waves, speed / (0.4 * sqrt(Boat.GRAVITY * k.length)), boat.anchor != null, boat.fits.has("tar_hull")) * delta if wet > 0.05 else 0.0
	var ground := _keel(boat, k)
	if ground != Vector3.INF and not boat.aground:
		var blow := grounding(speed, hardness(land, ground))
		if blow > 0.02:
			harm += blow
			land.sounds.crack(clampf(-14.0 + 20.0 * blow - at.distance_to(land.get_viewport().get_camera_3d().global_position) * 0.2, -40.0, 0.0))
			if boat.crewed():
				boat.said.emit("The hull strikes the ground.")
	boat.aground = ground != Vector3.INF
	if boat.hull < 0.3 and boat.hull + harm >= 0.3 and boat.crewed():
		boat.said.emit("The hull gives way to the sea: make for the shore, and mend it with G.")
	boat.hull = maxf(boat.hull, minf(boat.hull + harm, most))
	boat.bilge += leak(boat.kind, boat.hull, boat.fits.has("tar_hull")) * delta
	_blow(boat, k)
	if boat.anchor != null:
		_hold(boat, k)


## Where the keel touches the ground, or INF.
static func _keel(boat: Boat, k: Dictionary) -> Vector3:
	for z: float in [-0.42, 0.0, 0.42]:
		var at := boat.global_transform * Vector3(0, 0, z * k.length)
		if at.y < boat.landscape.world.height(at.x, at.z):
			return at
	return Vector3.INF


## The wind on the hull itself, which counts only in a storm, and squalls that turn her.
static func _blow(boat: Boat, k: Dictionary) -> void:
	var wind := boat.sky.wind
	var rough := smoothstep(8.0, 16.0, wind.length())
	if rough <= 0.0:
		return
	var press: float = 0.55 * Boat.AIR * k.length * (k.depth * 0.6 + 0.3) * wind.length() * rough
	boat.apply_central_force(Vector3(wind.x, 0, wind.y) * press)
	if boat.anchor == null and not boat.aground:
		boat.apply_torque(Vector3.UP * boat.mass * k.length * 0.05 * rough * (sin(boat.time * 0.7) + sin(boat.time * 1.9 + 2.0)))


## The pull of the rope once it is stretched.
static func _hold(boat: Boat, k: Dictionary) -> void:
	var bow := boat.global_transform * Vector3(0, k.depth, -k.length * 0.45)
	var to := Crossing.nearest(boat.anchor, bow) - bow
	to.y = 0.0
	var slack: float = 5.0 + 1.5 * maxf(-boat.anchor.y, 1.0)
	var pull := to.length() - slack
	if pull > 0.0:
		var arm := bow - boat.global_position
		var away := -(boat.linear_velocity + boat.angular_velocity.cross(arm)).dot(to.normalized())
		boat.apply_force(to.normalized() * boat.mass * minf(pull * 0.8 + maxf(away, 0.0) * 0.9, 4.0), arm)


## Casts the anchor, or weighs it; tells what happened.
static func turn_anchor(player: Player) -> void:
	var boat := player.boat
	if boat == null:
		return
	if boat.anchor != null:
		boat.drop(null)
		player.said.emit("Anchor up.")
		return
	if not boat.stone:
		if not player.has("anchor"):
			player.said.emit("No anchor: one is made of stones and rope.")
			return
		player.gain("anchor", -1)
		boat.stone = true
	var at := boat.global_position
	var depth := boat.landscape.depth(at.x, at.z)
	if depth > DEEPEST:
		player.said.emit("Too deep here for the anchor.")
		return
	boat.sail = 0.0
	boat.drop(Vector3(at.x, -maxf(depth, 0.0), at.z))
	boat.landscape.sounds.step("water", 6.0)
	player.said.emit("The anchor holds in %d m of water." % ceili(maxf(depth, 0.0)))
