## The castaway: moving, swimming, sailing, and staying alive.
class_name Player
extends Node3D

signal said(text: String)

const EYES := 1.66
## Code of the shelves of ice (`climate.rs`).
const ICE := 14
const REACH_CARRY := 60.0
## Meters per second on foot, and how much the legs change that in a second at most.
const WALK := 1.6
const PULL := 24.0
## What the hand can hold, in the order of the number keys.
const TOOLS: Array[String] = ["axe", "rod", "spear"]
## The camera behind the castaway: its distance on foot and aboard, and how far to the right.
const BEHIND := 3.0
const BEHIND_ABOARD := 5.5
const ASIDE := 0.45
## Aboard, the camera looks over the stern.
const ABOVE_ABOARD := 1.3

var landscape: Landscape
var sky: Sky3D
var camera: Camera3D
var woods: Woodcutting
var gathering: Gathering
var crafting: Crafting

var angling: Angling
var herds: Herds
var bears: Bears
var beacon: Beacon
var fallen: Fallen
var storm: Storm
var stations: Stations

var bag := {}
## The tool picked; `held` tells the one in the hand.
var tool := "axe"
## Meals taken in this run.
var meals := 0
var health := 100.0
var stamina := 100.0
var food := 80.0
## Comfort of the body, 0 frozen to 100 warm; and how soaked the clothes are.
var warmth := 90.0
## Seconds left of the help for the way home (`Fallen`).
var heart := 0.0
var soaked := 0.0
## Heat of the body, from 0 to 100, where it does harm (`Clothes`).
var heat := 0.0
## Everything that was ever in the bag: it gives ideas for new recipes.
var known := {}
var boat: Boat
var yaw := 0.0
var pitch := 0.0
var velocity := Vector3.ZERO
var swimming := false
## The clock of the waves, set by the game.
var time := 0.0
var busy := false
var felt := 15.0
## Seen from behind, or through the eyes.
var third := true
var body: Character
## Where the castaway lies, or null while up.
var lying: Variant = null
var fighting := Fighting.new()

var _swing := 0.0
## Whether axe and spear are shown in bronze.
var _shown := [false, false]
var _hand := Node3D.new()
var _airborne := false
## The velocity that the keys ask for, and how deep the water is, 1 at the hips.
var _wanted := Vector3.ZERO
var _wade := 0.0
var _handling: Handling
## Running, swimming or paddling: no rest for now.
var _working := false
var _torch := OmniLight3D.new()
## What the walls and the ground throw back on whoever holds the torch.
var _glow := OmniLight3D.new()
var _bob := 0.0
## The eyes, the way they look, and the share of the way back where the camera is, 0 at the eyes.
var _head := Vector3.ZERO
var _gaze := Basis()
var _away := 0.0
var _facing := 0.0


func setup(land: Landscape, air: Sky3D, eye: Camera3D) -> void:
	landscape = land
	add_to_group(Crossing.CROSSERS)
	sky = air
	camera = eye
	_build_hand()
	_torch.light_color = Color(1.0, 0.71, 0.44)
	_torch.omni_range = 14.0
	_torch.light_energy = 0.0
	_torch.shadow_enabled = true
	_torch.shadow_caster_mask = ~Character.LAYER & 0xFFFFFFFF
	camera.add_child(_torch)
	_glow.light_color = _torch.light_color
	_glow.omni_range = 4.0
	_glow.light_energy = 0.0
	camera.add_child(_glow)
	_torch.position = Vector3(0.35, -0.1, -0.5)
	add_child(fighting)
	fighting.setup(self)


## Takes the shape of the man or the woman.
func become(who: String) -> void:
	if body:
		body.queue_free()
	body = Character.new()
	add_child(body)
	body.setup(who)
	body.stepped.connect(_tread)
	body.hold(_tools())
	# The body leads the rod by its handle.
	body.tool("rod").rotation = Vector3.ZERO
	_handling = Handling.new()
	body.add_child(_handling)
	_handling.setup(body, landscape.wood_material("cut"), Landscape.plain(Color(0.45, 0.36, 0.22)))
	_facing = yaw
	_shown = []


## Goes on at the other side of the seam, the camera too; a boat follows as what is adrift does.
func cross(by: Vector3) -> void:
	position += by
	_head += by
	camera.global_position += by
	if body:
		body.placed()


## Nothing in the hand while the camera films something else.
func put_away() -> void:
	_hand.visible = false


func _build_hand() -> void:
	camera.add_child(_hand)
	_hand.add_child(_tools())
	_hand.position = Vector3(0.34, -0.36, -0.62)
	_hand.rotation_degrees = Vector3(-18, 12, -14)


## Every tool in one place, for the hand to show one of them.
func _tools() -> Node3D:
	var all := Node3D.new()
	var rod := MeshInstance3D.new()
	var cut := landscape.wood_material("cut")
	var cord := Landscape.plain(Color(0.45, 0.36, 0.22))
	rod.mesh = Kit.new().pole(Vector3(0, -0.28, 0), Vector3(0, 2.1, -0.12), 0.014, cut, null, 0.35).pole(Vector3(0, 0.10, 0), Vector3(0, 0.32, -0.01), 0.018, cord).mesh()
	# The rod points ahead and up, as one holds it over the water.
	rod.rotation.x = -0.75
	var spear := MeshInstance3D.new()
	spear.mesh = spear_mesh(cut, cord)
	var parts := [_axe(), rod, spear]
	for k in TOOLS.size():
		parts[k].name = TOOLS[k]
		all.add_child(parts[k])
	return all


static func spear_mesh(cut: Material, cord: Material) -> ArrayMesh:
	var kit := Kit.new().pole(Vector3(0, -0.9, 0), Vector3(0, 0.95, 0), 0.014, cut).pole(Vector3(0, 0.84, 0), Vector3(0, 0.95, 0), 0.018, cord)
	var point := Transform3D(Basis().scaled(Vector3(0.35, 1.9, 0.9)), Vector3(0, 1.03, 0))
	return kit.add(Shapes.stone(0.045, 17), point, [Landscape.plain(Color(0.20, 0.19, 0.19), 0.5)]).mesh()


## The tool in the hand: the one picked, or else the first in the bag; empty for none.
func held() -> String:
	if swimming or boat:
		return ""
	if owns(tool):
		return tool
	for t in TOOLS:
		if owns(t):
			return t
	return ""


func take_tool(which: int) -> void:
	if which < TOOLS.size() and owns(TOOLS[which]):
		tool = TOOLS[which]
		angling.reel_in()


static func bronze_metal() -> ShaderMaterial:
	return Landscape.plain(Color(0.62, 0.40, 0.17), 0.32)


## Gives the heads of axe and spear the look of the best one in the bag.
func _shine() -> void:
	var marks := [bronze("axe"), bronze("spear")]
	if marks == _shown:
		return
	_shown = marks
	for part: Node in [_hand.get_child(0).get_node("axe"), body.tool("axe")]:
		part.get_child(1).material_override = bronze_metal() if marks[0] else Landscape.plain(Color(0.30, 0.29, 0.28), 0.6)
	for part: MeshInstance3D in [_hand.get_child(0).get_node("spear"), body.tool("spear")]:
		part.set_surface_override_material(part.mesh.get_surface_count() - 1, bronze_metal() if marks[1] else null)


## Where the line leaves the rod.
func rod_tip() -> Vector3:
	var rod: Node3D = body.tool("rod") if _away > 0.0 else _hand.get_child(0).get_node("rod")
	return rod.global_transform * Vector3(0, 2.1, -0.12)


func on_ground() -> bool:
	return not _airborne


## Whether the keys ask to go somewhere.
func goes() -> bool:
	return _wanted != Vector3.ZERO


## Depth of the water about the legs, 1 at the hips.
func wading() -> float:
	return _wade


func head() -> Vector3:
	return _head


func _axe() -> Node3D:
	var axe := Node3D.new()
	var handle := MeshInstance3D.new()
	handle.mesh = Shapes.rod(0.62, 0.013)
	handle.material_override = landscape.wood_material("cut")
	axe.add_child(handle)
	var head := MeshInstance3D.new()
	head.mesh = Shapes.stone(0.06, 17)
	head.scale = Vector3(0.34, 0.8, 1.55)
	head.position = Vector3(0, 0.24, -0.04)
	head.material_override = Landscape.plain(Color(0.30, 0.29, 0.28), 0.6)
	axe.add_child(head)
	return axe


func weight() -> float:
	var sum := 0.0
	for key: String in bag:
		sum += Items.ALL[key].mass * bag[key]
	return sum


func has(key: String, count := 1) -> bool:
	return bag.get(key, 0) >= count


## Whether a tool is in the bag, of flint or of bronze.
func owns(what: String) -> bool:
	return has(what) or has("bronze_" + what)


## Whether the one that the hand takes is of bronze.
func bronze(what: String) -> bool:
	return has("bronze_" + what)


func working() -> bool:
	return _working


func gain(key: String, count := 1) -> void:
	known[key] = true
	bag[key] = bag.get(key, 0) + count
	if bag[key] <= 0:
		bag.erase(key)


func look(relative: Vector2) -> void:
	yaw = wrapf(yaw - relative.x * 0.0022, -PI, PI)
	pitch = clampf(pitch - relative.y * 0.0022, -1.5, 1.5)


## From the eyes to what is in the middle of the picture, which the camera sees from elsewhere.
func eye_forward() -> Vector3:
	var ahead := -_gaze.z
	if _away <= 0.0:
		return ahead
	var from := camera.global_position
	var reach := from.distance_to(_head)
	for k in 14:
		var at := from + ahead * (reach + k * 0.15)
		if k == 13 or landscape.buried(at):
			return (at - _head).normalized()
	return ahead


## Where the line of sight through the middle of the picture passes the head: aims at far things
## start there, along `ahead`.
func sight() -> Vector3:
	var from := camera.global_position
	return from + ahead() * maxf((_head - from).dot(ahead()), 0.0)


func ahead() -> Vector3:
	return -_gaze.z


func advance(delta: float) -> void:
	if boat:
		_ride(delta)
	else:
		_walk(delta)
	_film(delta)
	_pose(delta)
	_live(delta)
	_swing = maxf(_swing - delta * 2.4, 0.0)
	var now := held()
	_shine()
	_hand.visible = now != "" and _away <= 0.0
	body.armed(now if _away > 0.0 else "")
	for part in _hand.get_child(0).get_children():
		part.visible = part.name == now
	# A spear goes ahead, an axe comes down.
	var blow := fighting.reach()
	var stroke := sin(_swing * PI) if absf(blow) < 0.01 else blow if now != "spear" else 0.0
	_hand.position.z = -0.62 - 0.45 * (blow if now == "spear" else 0.0)
	_hand.rotation_degrees = Vector3(-18 - 75 * stroke, 12, -14 + 20 * stroke + 62.0 * float(fighting.guard))
	_torch.light_energy = move_toward(_torch.light_energy, 2.6 * (0.9 + 0.1 * sin(time * 17.0) * float(not has("lamp"))) if (has("torch") or has("lamp")) and in_dark() and not swimming else 0.0, delta * 6.0)
	_glow.light_energy = 0.2 * _torch.light_energy if third else 0.0


## Whether a torch helps where the castaway is.
func in_dark() -> bool:
	return minf(sky.day_light(), landscape.cave.daylight(_head)) < 0.35


## Places the camera: at the eyes, or behind them as far as ground, trunks and sea leave room.
func _film(delta: float) -> void:
	camera.global_basis = _gaze
	var want := 0.0
	if third:
		var side := _head + _gaze.x * ASIDE + Vector3.UP * 0.12
		side = _head.lerp(side, _room(_head, side))
		if boat:
			side.y += ABOVE_ABOARD
		var back := side + _gaze.z * (BEHIND_ABOARD if boat else BEHIND)
		back.y = maxf(back.y, _floor(back))
		# Neither the way from the shoulder nor that from the head may cross a roof.
		want = minf(_room(side, back), crafting.under_roof(_head, back))
		# With too little room, the eyes see better than a camera in the neck.
		var long := side.distance_to(back)
		# Closes in at once, and draws back slowly.
		var share := minf(want, maxf(_away + delta * 1.2, 0.8 / long))
		var place := side.lerp(back, share)
		if want * long > (0.8 if _away > 0.0 else 1.2) and crafting.under_roof(_head, place) >= 1.0:
			_away = share
			camera.global_position = place
			_torch.global_position = _head + _gaze.x * 0.35 - _gaze.z * 0.5
			_glow.global_position = _head + _gaze.x * 0.5 + _gaze.z * 1.4
			body.seen(true)
			return
	_away = 0.0
	camera.global_position = _head
	_torch.position = Vector3(0.35, -0.1, -0.5)
	body.seen(false)


## The lowest place for the camera: over the ground, and over the waves.
func _floor(at: Vector3) -> float:
	if landscape.cave.holds(_head):
		return minf(landscape.cave.rock.height(at.x, at.z) + 0.3, _head.y)
	var ground := landscape.ground_at(at) + 0.3
	return maxf(ground, landscape.sea_height(at.x, at.z, time) + 0.6) if ground < 3.0 else ground


## Share of the way between two places that is free of ground, trunks and roofs.
func _room(from: Vector3, to: Vector3) -> float:
	var free := crafting.under_roof(from, to)
	if landscape.cave.near(from) or landscape.cave.near(to):
		free = minf(free, landscape.cave.rock.free_way(from, to, 0.22))
		if landscape.cave.holds(from):
			return free
	for k in range(1, 13):
		var at := from.lerp(to, k / 12.0)
		if landscape.buried(at, 0.2) or woods.in_trunk(at, 0.2) or landscape.forest.holds(at, 0.15):
			free = minf(free, (k - 1) / 12.0)
			break
	var a := Vector2(from.x, from.z)
	var way := Vector2(to.x, to.z) - a
	for t in landscape.world.trees_near(from.x, from.z, way.length() + 1.5):
		var room := woods.diameter(int(t.w), t.z) * 0.55 + 0.2
		var trunk := Vector2(t.x, t.y) - a
		# Where the way enters the circle about the trunk.
		var along := trunk.dot(way) / maxf(way.length(), 0.001)
		var off := trunk.length_squared() - along * along
		if along > 0.0 and off < room * room:
			free = minf(free, maxf(along - sqrt(room * room - off), 0.0) / maxf(way.length(), 0.001))
	return free


## Moves the body like the castaway: it turns to where it goes, or to what it works at. Through
## the eyes it turns with the view, so that its shadow steps sideways and back.
func _pose(delta: float) -> void:
	if lying != null:
		body.global_transform = lying
		body.stay(delta)
		return
	if boat:
		var raft := boat.kind == "raft"
		body.keep("paddle" if raft and boat.paddle != 0.0 else "")
		body.global_transform = boat.global_transform.orthonormalized() * Transform3D(Basis(), Vector3(0, boat.deck_height() - (0.14 if boat.kind == "dugout" else 0.0), Boat.KINDS[boat.kind].length * 0.30))
		_facing = boat.global_rotation.y
		var state := "" if raft else "paddle" if boat.paddle != 0.0 else "steer" if boat.kind == "karve" else "sit"
		body.stay(delta, "hoist" if boat.hauling else state)
		_handling.follow(boat, _away > 0.0)
		return
	_handling.follow(null, false)
	var pace := Vector2(velocity.x, velocity.z).length()
	var aim := _facing
	var leap: Variant = fighting.heading()
	if leap != null:
		aim = leap
	elif body.down():
		pass
	elif body.acting() or _swing > 0.0 or _away <= 0.0 or fighting.guard:
		aim = yaw
	elif pace > 0.25:
		aim = atan2(-velocity.x, -velocity.z)
	_facing = lerp_angle(_facing, aim, 1.0 - exp((-9.0 if leap == null else -20.0) * delta))
	body.global_basis = Basis(Vector3.UP, _facing)
	# The swimmer lies in the surface, head and pack out of the water.
	var lift := 0.36 if swimming and pace > 0.25 else 0.0
	body.position = Vector3(0, move_toward(body.position.y, lift, delta * 0.9) if swimming else 0.0, 0)
	if swimming:
		body.stay(delta, "swim" if pace > 0.25 else "float")
	else:
		Bearing.show(self)
		body.walk(delta, velocity, _wanted, aim, _airborne, _wade, Vector2(wrapf(yaw - _facing, -PI, PI), pitch), _ground)


## Direction of the ground under a foot near the castaway, and its height as w.
func _ground(at: Vector3) -> Vector4:
	var land := landscape.ground_at(at)
	var top := maxf(crafting.building.foothold(at, landscape.rest(at).y), landscape.ice.top(at))
	var up := Vector3.UP if top > land + 0.02 else landscape.slant(at)
	return Vector4(up.x, up.y, up.z, top)


## The sound of a foot that comes down.
func _tread(pace: float) -> void:
	if not boat and not swimming:
		var wading := position.y < landscape.sea_height(position.x, position.z, time) - 0.03
		var wood := crafting.building.under(position)
		landscape.sounds.step("water" if wading else "stone" if wood else landscape.footing(position), pace)


func _walk(delta: float) -> void:
	var floe := landscape.ice.top(position)
	var ground := maxf(landscape.ground_at(position), floe)
	var sea := landscape.sea_height(position.x, position.z, time) if ground < 3.0 else -100.0
	swimming = sea - maxf(ground, position.y) > 1.25 and sea - ground > 1.35
	var input := Vector2.ZERO if busy or fighting.helpless() else Input.get_vector("left", "right", "forward", "back")
	var way := Basis(Vector3.UP, yaw) * Vector3(input.x, 0, input.y)
	var running := Input.is_action_pressed("run") and stamina > 2.0 and input != Vector2.ZERO
	# Walking into a storm wears one out.
	var against := storm.against(way)
	_working = running or against > 0.25 or (swimming and input != Vector2.ZERO)
	var slope := Vector3.UP if floe > -INF or crafting.building.under(position) else landscape.slant(position)
	_wanted = Vector3.ZERO
	_wade = 0.0
	if swimming:
		var pace := 1.5 if running else 0.9
		velocity.x = lerpf(velocity.x, way.x * pace, 1.0 - exp(-3.0 * delta))
		velocity.z = lerpf(velocity.z, way.z * pace, 1.0 - exp(-3.0 * delta))
		position.y = lerpf(position.y, sea - 1.42, 1.0 - exp(-7.0 * delta))
		velocity.y = 0.0
		position += landscape.current(position) * delta
		stamina -= delta * (3.0 if running else 0.7) * float(input != Vector2.ZERO)
		soaked = 1.0
	else:
		var burden := clampf((weight() - 25.0) / REACH_CARRY, 0.0, 0.7)
		var pace := (5.4 if running else WALK) * (1.0 - burden) * fighting.pace()
		pace *= (1.0 - 0.55 * against) * (0.6 if against > 0.25 and stamina < 5.0 else 1.0)
		stamina -= delta * 5.0 * against
		# Climbing costs speed, and nobody walks up a face of rock.
		var climb := -(slope.x * way.x + slope.z * way.z) / maxf(slope.y, 0.2)
		pace *= clampf(1.0 - maxf(climb, 0.0) * 0.75, 0.0, 1.0)
		var wade := clampf((sea - ground) / 1.2, 0.0, 1.0)
		pace *= 1.0 - 0.6 * wade
		pace *= Clothes.grip(self, floe > -INF or landscape.world.biome(position.x, position.z) == ICE)
		if crafting.building.on_stairs(position):
			pace *= 0.55
		_wanted = way * pace
		_wade = wade
		# Who runs cannot turn on the spot: legs change a velocity only so fast.
		var change := ((_wanted - velocity) * Vector3(1, 0, 1) * (1.0 - exp(-11.0 * delta))).limit_length(PULL * delta)
		velocity += change
		if slope.y < 0.62 and not _airborne:
			velocity += Vector3(slope.x, 0, slope.z) * 7.0 * delta
		velocity.y -= 9.81 * delta
		if not _airborne and not busy and Input.is_action_just_pressed("jump") and stamina > 8.0:
			velocity.y = 4.1
			stamina -= 7.0
			_airborne = true
		if running:
			stamina -= delta * 7.0
		soaked = maxf(soaked, wade * 0.6)
	var blow := 0.0
	velocity = fighting.carried(velocity)
	position += velocity * delta
	# Low rocks and trunks are stepped on, the others stop the walker.
	var rest: Vector3 = landscape.ice.stand(landscape.rest(position), position.y, delta)
	position.x = rest.x
	position.z = rest.z
	ground = crafting.building.stand(position, rest.y)
	var ceiling := crafting.building.ceiling(position)
	if landscape.cave.holds(position):
		ceiling = minf(ceiling, landscape.cave.rock.roof(position))
	elif landscape.crags.rock.holds(position):
		ceiling = minf(ceiling, landscape.crags.rock.roof(position))
	if velocity.y > 0.0 and position.y + 1.8 > ceiling:
		velocity.y = 0.0
		position.y = maxf(ceiling - 1.8, ground)
	if not swimming:
		if position.y <= ground or (not _airborne and position.y < ground + 0.45):
			blow = Blows.fall(-velocity.y)
			var landed := _airborne and velocity.y < -2.0
			position.y = ground
			velocity.y = 0.0
			_airborne = false
			if landed:
				_tread(5.0)
				if blow > 0.0:
					body.act("land_hard")
				elif not body.acting() and not goes():
					body.act("land")
		else:
			_airborne = true
	if blow > 0.0:
		hurt(blow, null, "a fall")
	if not landscape.cave.holds(position):
		_push_out_of_trunks()
		position = landscape.landmarks.push_out(stations.push_out(beacon.push_out(crafting.push_out(position))))
	if landscape.cave.near(position):
		position = landscape.cave.rock.push_out(position)
	elif landscape.crags.rock.holds(position):
		position = landscape.crags.rock.push_out(position)
	_bob += Vector2(velocity.x, velocity.z).length() * delta * float(not _airborne)
	_head = position + Vector3(0, EYES + (0.0 if third else 0.035 * sin(_bob * 4.2)), 0)
	_gaze = Basis.from_euler(Vector3(pitch + fighting.tilt.x, yaw, fighting.tilt.y))


func _push_out_of_trunks() -> void:
	for t in landscape.world.trees_near(position.x, position.z, 1.7):
		var away := Vector2(position.x - t.x, position.z - t.y)
		var room := woods.diameter(int(t.w), t.z) * 0.55 + 0.28
		if away.length() < room:
			var out := away.normalized() * room if away.length() > 0.001 else Vector2(room, 0)
			position.x = t.x + out.x
			position.z = t.y + out.y


func _ride(delta: float) -> void:
	swimming = false
	var input := Vector2.ZERO if busy else Input.get_vector("left", "right", "forward", "back")
	boat.rudder = move_toward(boat.rudder, input.x, delta * 1.8)
	boat.hauling = false
	if Boat.KINDS[boat.kind].sail > 0.0:
		if not busy and Input.is_action_pressed("hoist"):
			boat.hauling = boat.sail < 1.0
			boat.sail = minf(boat.sail + delta * 0.45, 1.0)
		if not busy and Input.is_action_pressed("lower"):
			boat.sail = maxf(boat.sail - delta * 0.6, 0.0)
	boat.paddle = -input.y if stamina > 1.0 else 0.0
	stamina -= absf(boat.paddle) * delta * 0.35
	_working = boat.paddle != 0.0
	boat.load_mass = 78.0 + weight()
	var seat := Vector3(0, boat.deck_height(), Boat.KINDS[boat.kind].length * 0.30)
	position = boat.global_transform * seat
	velocity = boat.linear_velocity
	# The head keeps steadier than the hull.
	var height := 1.45 if boat.kind != "dugout" else 1.0
	_head = _head.lerp(position + boat.global_basis.y * height, 1.0 - exp(-14.0 * delta))
	var tilt := boat.global_basis.orthonormalized()
	var level := Basis(Vector3.UP, tilt.get_euler().y)
	var frame := Basis(level.get_rotation_quaternion().slerp(tilt.get_rotation_quaternion(), 0.35))
	_gaze = frame * Basis.from_euler(Vector3(pitch, yaw, 0))


func board(which: Boat) -> void:
	boat = which
	yaw = 0.0
	pitch = -0.05
	_head = boat.global_position + Vector3(0, 1.6, 0)


func leave() -> void:
	var side := boat.global_transform * Vector3(Boat.KINDS[boat.kind].beam * 0.5 + 0.7, 0.4, 0)
	yaw = wrapf(yaw + boat.global_basis.get_euler().y, -PI, PI)
	boat.paddle = 0.0
	boat.rudder = 0.0
	boat.hauling = false
	body.keep("")
	boat.load_mass = 0.0
	boat = null
	position = side
	position.y = maxf(side.y, landscape.ground_at(side))
	velocity = Vector3.ZERO


## Hunger, cold and fatigue.
func _live(delta: float) -> void:
	var pace := delta * maxf(sky.speed, 1.0)
	food = maxf(food - pace * 0.045, 0.0)
	if not _working and (velocity.length() < 2.6 or boat != null):
		stamina += delta * (9.0 if food > 15.0 else 4.0) * (0.5 if warmth < 30.0 or fighting.guard else 1.0)
	if heart > 0.0:
		heart -= delta
		stamina += delta * 4.0
	stamina = clampf(stamina, 0.0, 100.0)
	var cover := crafting.cover(position)
	var fire := crafting.fire_heat(position)
	var lapse := EmbrumeWorld.lapse() * maxf(position.y, 0.0)
	var rain: float = 0.0 if cover.roof else sky.here.rain
	soaked = clampf(soaked + pace * (rain * 0.004 - 0.004 - 0.03 * fire), 0.0, 1.0)
	var gale: float = sky.wind.length() * (1.0 - 0.85 * cover.walls) * (1.0 - storm.lee)
	# Deep in the rock the air keeps the mean of the year.
	var air := lerpf(landscape.world.ground(position.x, position.z).x, sky.here.temperature - lapse, landscape.cave.openness(position))
	# What the skin feels: the wind counts more in wet clothes.
	felt = air - gale * (0.35 + 0.65 * soaked) - 6.0 * soaked + 22.0 * fire
	felt += Clothes.warmth(self)
	if heart > 0.0:
		felt += 9.0
	if swimming:
		felt = landscape.world.ground(position.x, position.z).x - 7.0
	var moving := clampf(velocity.length() / 5.0, 0.0, 1.0) * float(boat == null)
	var aim := clampf(100.0 * smoothstep(-6.0, 15.0, felt + 7.0 * moving), 0.0, 100.0)
	warmth = move_toward(warmth, aim, pace * (0.9 if swimming else 0.35) * (1.0 + 3.0 * fire) * (1.0 + storm.force * (1.0 - cover.walls) if aim < warmth else 1.0))
	Clothes.swelter(self, delta, pace, cover.roof, fire)
	if warmth < 12.0:
		ail(pace * 0.5, "cold")
	if food <= 0.0:
		ail(pace * 0.25, "hunger")
	if swimming and stamina <= 0.0:
		ail(delta * 6.0, "drowning")
	fighting.advance(delta, pace, fire)
	if food > 30.0 and warmth > 40.0 and heat < 80.0:
		health += pace * 0.22 * (1.6 if food > 65.0 else 1.0)
	health = minf(health, fighting.most())


## A blow from a place, null for a fall. It can be dodged and held off, and leaves a wound.
func hurt(amount: float, from: Variant, by := "wounds") -> void:
	ail(fighting.suffer(amount, from), by)


## Loses health to a blow, or slowly to cold, hunger and water.
func ail(amount: float, by: String) -> void:
	if Trial.safe:
		fighting.wounds = 0.0
		return
	health -= amount
	if health <= 0.0:
		health = 0.0
		_wake("You died of %s." % by if by != "drowning" else "You drowned.")


## What was carried stays where the castaway fell; they come to at the last bed, or on the first beach.
func _wake(how: String) -> void:
	if boat:
		leave()
	var left := fallen.leave(position, bag, sky.hours)
	body.keep("")
	bag.clear()
	var passing := Passing.new()
	get_parent().add_child(passing)
	passing.setup(how, "" if left.is_empty() else "What you carried drifts where you fell. The map shows it." if left.afloat else "What you carried lies where you fell. The map shows it.")
	fighting.rest(1.0)
	health = 60.0
	food = 45.0
	warmth = 60.0
	stamina = 60.0
	soaked = 0.0
	heat = 0.0
	position = crafting.waking_place()
	velocity = Vector3.ZERO


## One use of what is in the hand.
func swing() -> void:
	if _swing > 0.05 or held() == "":
		return
	if held() == "rod":
		angling.use()
		return
	if fighting.strike():
		_swing = 1.0
		return
	if held() == "spear":
		fighting.cast()
		_swing = 1.0
		return
	if stamina < 6.0:
		said.emit("Too tired.")
		return
	_swing = 1.0
	body.act("chop")
	stamina -= 5.0
	var tree: Variant = tree_ahead()
	if tree != null:
		landscape.sounds.chop()
		bears.noise(position, 25.0)
		woods.strike(tree, position, 2.0 if bronze("axe") else 1.0)


## The tree that the castaway looks at from close by. None grows through the rock of the cave.
func tree_ahead() -> Variant:
	return null if landscape.cave.holds(position) else woods.aimed(_head, eye_forward())


## What the action key would do here: a text, and an action when there is one.
func offer() -> Dictionary:
	var lost := fallen.offer(self)
	if not lost.is_empty():
		return lost
	if boat:
		return {text = "Leave the boat", act = leave}
	var table := landscape.cave.offer(self)
	if not table.is_empty():
		return table
	var cell: Variant = gathering.aimed(_head, eye_forward())
	if cell != null:
		var kind := gathering.kind_of(cell)
		var lacks := Seams.lacks(kind, self)
		if lacks != "":
			return {text = "%s (needs a %s)" % [Items.ALL[kind].name, lacks]}
		return {text = "Take: %s" % Items.ALL[kind].name.to_lower(), act = func() -> void:
			gain(gathering.take(cell), Seams.gives(kind))
			body.act("pluck" if kind == "berries" else "gather")
			landscape.sounds.pick()}
	var prey := herds.offer(sight(), ahead())
	if prey.is_empty() and bears:
		prey = bears.offer(sight(), ahead())
	if not prey.is_empty():
		return prey
	var work := stations.offer(self, crafting.opened.emit.bind({work = stations.beside(position)}))
	if not work.is_empty():
		return work
	var thing := crafting.thing(_head, eye_forward())
	if not thing.is_empty():
		return crafting.offer(thing)
	var piece := crafting.building.aimed(_head, eye_forward(), 2.4)
	if piece.get("kind", "") == "doorway":
		return {text = "Close the door" if piece.open else "Open the door", act = crafting.building.turn_door.bind(piece)}
	var near := crafting.boat_near(position)
	if near:
		return {text = "Board: %s" % Boat.KINDS[near.kind].name.to_lower(), act = board.bind(near)}
	if crafting.in_lean_to(position):
		return {text = "Sleep until morning", act = crafting.sleep}
	if held() == "rod":
		var water := angling.offer()
		if not water.is_empty():
			return water
	var tuft := gathering.tuft(_head, eye_forward()) if not swimming else {}
	if not tuft.is_empty():
		return {text = "Pluck: %s, for fibre" % tuft.key.replace("_", " "), act = func() -> void:
			gain("fibre", gathering.pluck(tuft))
			body.act("gather")
			landscape.sounds.pick()}
	var tree: Variant = tree_ahead() if not swimming else null
	if tree != null:
		var s := landscape.world.species(landscape.world.tree_species(int(tree.w)))
		var hint := "" if owns("axe") else " (needs an axe)"
		return {text = "%s, %s — %.0f m, %.0f cm%s" % [s.name, s.latin, tree.z, woods.diameter(int(tree.w), tree.z) * 100.0, hint]}
	return {}


func eat(key: String) -> void:
	var value: float = Items.ALL[key].get("food", 0.0)
	if value > 0.0 and has(key):
		gain(key, -1)
		food = minf(food + value, 100.0)
		health = minf(health + value * 0.2, fighting.most())
		warmth = minf(warmth + (25.0 if key == "stew" else 0.0), 100.0)
		meals += 1
		if boat == null:
			body.act("eat")


## Cools the body, and helps against cold and fatigue for some minutes.
func drink() -> void:
	if has("draught"):
		gain("draught", -1)
		heat = 0.0
		heart = maxf(heart, Fallen.HELP)
		stamina = 100.0
		said.emit("Bitter. The heat leaves you, and so does the weight of your legs.")
