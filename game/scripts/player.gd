## The castaway: moving, swimming, sailing, and staying alive.
class_name Player
extends Node3D

signal said(text: String)

const EYES := 1.66
const REACH_CARRY := 60.0

var landscape: Landscape
var sky: Sky3D
var camera: Camera3D
var woods: Woodcutting
var gathering: Gathering
var crafting: Crafting

var bag := {}
var health := 100.0
var stamina := 100.0
var food := 80.0
## Comfort of the body, 0 frozen to 100 warm; and how soaked the clothes are.
var warmth := 90.0
var soaked := 0.0
var boat: Boat
var yaw := 0.0
var pitch := 0.0
var velocity := Vector3.ZERO
var swimming := false
var time := 0.0
var busy := false
var felt := 15.0

var _swing := 0.0
var _hand := Node3D.new()
var _step := 0.0
var _airborne := false
## Running, swimming or paddling: no rest for now.
var _working := false
var _torch := OmniLight3D.new()
var _bob := 0.0


func setup(land: Landscape, air: Sky3D, eye: Camera3D) -> void:
	landscape = land
	sky = air
	camera = eye
	_build_hand()
	_torch.light_color = Color(1.0, 0.62, 0.28)
	_torch.omni_range = 14.0
	_torch.light_energy = 0.0
	_torch.shadow_enabled = true
	camera.add_child(_torch)
	_torch.position = Vector3(0.35, -0.1, -0.5)


func _build_hand() -> void:
	camera.add_child(_hand)
	var handle := MeshInstance3D.new()
	handle.mesh = Shapes.rod(0.62, 0.013)
	handle.material_override = landscape.wood_material("cut")
	_hand.add_child(handle)
	var head := MeshInstance3D.new()
	head.mesh = Shapes.stone(0.06, 17)
	head.scale = Vector3(0.34, 0.8, 1.55)
	head.position = Vector3(0, 0.24, -0.04)
	head.material_override = Landscape.plain(Color(0.30, 0.29, 0.28), 0.6)
	_hand.add_child(head)
	_hand.position = Vector3(0.34, -0.36, -0.62)
	_hand.rotation_degrees = Vector3(-18, 12, -14)


func weight() -> float:
	var sum := 0.0
	for key: String in bag:
		sum += Items.ALL[key].mass * bag[key]
	return sum


func has(key: String, count := 1) -> bool:
	return bag.get(key, 0) >= count


func gain(key: String, count := 1) -> void:
	bag[key] = bag.get(key, 0) + count
	if bag[key] <= 0:
		bag.erase(key)


func look(relative: Vector2) -> void:
	yaw = wrapf(yaw - relative.x * 0.0022, -PI, PI)
	pitch = clampf(pitch - relative.y * 0.0022, -1.5, 1.5)


func eye_forward() -> Vector3:
	return -camera.global_basis.z


func advance(delta: float) -> void:
	time += delta
	if boat:
		_ride(delta)
	else:
		_walk(delta)
	_live(delta)
	_swing = maxf(_swing - delta * 2.4, 0.0)
	_hand.visible = has("axe") and not swimming and boat == null
	_hand.rotation_degrees = Vector3(-18 - 75 * sin(_swing * PI), 12, -14 + 20 * sin(_swing * PI))
	_torch.light_energy = move_toward(_torch.light_energy, 2.6 * (0.9 + 0.1 * sin(time * 17.0)) if has("torch") and sky.day_light() < 0.35 and not swimming else 0.0, delta * 6.0)


func _walk(delta: float) -> void:
	var ground := landscape.world.height(position.x, position.z)
	var sea := landscape.sea_height(position.x, position.z, time) if ground < 3.0 else -100.0
	swimming = sea - maxf(ground, position.y) > 1.25 and sea - ground > 1.35
	var input := Vector2.ZERO if busy else Input.get_vector("left", "right", "forward", "back")
	var way := Basis(Vector3.UP, yaw) * Vector3(input.x, 0, input.y)
	var running := Input.is_action_pressed("run") and stamina > 2.0 and input != Vector2.ZERO
	_working = running or (swimming and input != Vector2.ZERO)
	var slope := landscape.world.normal(position.x, position.z)
	if swimming:
		var pace := 1.5 if running else 0.9
		velocity.x = lerpf(velocity.x, way.x * pace, 1.0 - exp(-3.0 * delta))
		velocity.z = lerpf(velocity.z, way.z * pace, 1.0 - exp(-3.0 * delta))
		position.y = lerpf(position.y, sea - 1.42, 1.0 - exp(-7.0 * delta))
		velocity.y = 0.0
		stamina -= delta * (3.0 if running else 0.7) * float(input != Vector2.ZERO)
		soaked = 1.0
	else:
		var burden := clampf((weight() - 25.0) / REACH_CARRY, 0.0, 0.7)
		var pace := (5.4 if running else 2.1) * (1.0 - burden)
		# Climbing costs speed, and nobody walks up a face of rock.
		var climb := -(slope.x * way.x + slope.z * way.z) / maxf(slope.y, 0.2)
		pace *= clampf(1.0 - maxf(climb, 0.0) * 0.75, 0.0, 1.0)
		var wade := clampf((sea - ground) / 1.2, 0.0, 1.0)
		pace *= 1.0 - 0.6 * wade
		velocity.x = lerpf(velocity.x, way.x * pace, 1.0 - exp(-11.0 * delta))
		velocity.z = lerpf(velocity.z, way.z * pace, 1.0 - exp(-11.0 * delta))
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
	position += velocity * delta
	ground = landscape.world.height(position.x, position.z)
	if not swimming:
		if position.y <= ground or (not _airborne and position.y < ground + 0.45):
			if velocity.y < -9.0:
				blow = pow(-velocity.y - 8.0, 2.0) * 2.0
			position.y = ground
			velocity.y = 0.0
			_airborne = false
		else:
			_airborne = true
	if blow > 0.0:
		hurt(blow, "a fall")
	_push_out_of_trunks()
	_bob += Vector2(velocity.x, velocity.z).length() * delta * float(not _airborne)
	camera.position = position + Vector3(0, EYES + 0.035 * sin(_bob * 4.2), 0)
	camera.rotation = Vector3(pitch, yaw, 0)
	if _bob - _step > 1.5 and not swimming:
		_step = _bob
		landscape.sounds.step(landscape.world.ground(position.x, position.z), sea > ground)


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
	if Boat.KINDS[boat.kind].sail > 0.0:
		if not busy and Input.is_action_pressed("hoist"):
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
	camera.global_position = camera.global_position.lerp(position + boat.global_basis.y * height, 1.0 - exp(-14.0 * delta))
	var tilt := boat.global_basis.orthonormalized()
	var level := Basis(Vector3.UP, tilt.get_euler().y)
	var frame := Basis(level.get_rotation_quaternion().slerp(tilt.get_rotation_quaternion(), 0.35))
	camera.global_basis = frame * Basis.from_euler(Vector3(pitch, yaw, 0))


func board(which: Boat) -> void:
	boat = which
	yaw = 0.0
	pitch = -0.05
	camera.global_position = boat.global_position + Vector3(0, 1.6, 0)


func leave() -> void:
	var side := boat.global_transform * Vector3(Boat.KINDS[boat.kind].beam * 0.5 + 0.7, 0.4, 0)
	yaw = wrapf(yaw + boat.global_basis.get_euler().y, -PI, PI)
	boat.paddle = 0.0
	boat.rudder = 0.0
	boat.load_mass = 0.0
	boat = null
	position = side
	position.y = maxf(side.y, landscape.world.height(side.x, side.z))
	velocity = Vector3.ZERO


## Hunger, cold and fatigue.
func _live(delta: float) -> void:
	var pace := delta * maxf(sky.speed, 1.0)
	food = maxf(food - pace * 0.045, 0.0)
	if not _working and (velocity.length() < 2.6 or boat != null):
		stamina += delta * (9.0 if food > 15.0 else 4.0) * (0.5 if warmth < 30.0 else 1.0)
	stamina = clampf(stamina, 0.0, 100.0)
	var sheltered := crafting.sheltered(position)
	var fire := crafting.fire_heat(position)
	var lapse := EmbrumeWorld.lapse() * maxf(position.y, 0.0)
	var rain: float = 0.0 if sheltered else sky.here.rain
	soaked = clampf(soaked + pace * (rain * 0.004 - 0.004 - 0.03 * fire), 0.0, 1.0)
	var gale := sky.wind.length() * (0.25 if sheltered else 1.0)
	# What the skin feels: the wind counts more in wet clothes.
	felt = sky.here.temperature - lapse - gale * (0.35 + 0.65 * soaked) - 6.0 * soaked + 22.0 * fire
	if swimming:
		felt = landscape.world.ground(position.x, position.z).x - 7.0
	var moving := clampf(velocity.length() / 5.0, 0.0, 1.0) * float(boat == null)
	var aim := clampf(100.0 * smoothstep(-6.0, 15.0, felt + 7.0 * moving), 0.0, 100.0)
	warmth = move_toward(warmth, aim, pace * (0.9 if swimming else 0.35) * (1.0 + 3.0 * fire))
	if warmth < 12.0:
		hurt(pace * 0.5, "cold")
	if food <= 0.0:
		hurt(pace * 0.25, "hunger")
	if swimming and stamina <= 0.0:
		hurt(delta * 6.0, "drowning")
	if food > 30.0 and warmth > 40.0:
		health = minf(health + pace * 0.22, 100.0)


func hurt(amount: float, by: String) -> void:
	health -= amount
	if health <= 0.0:
		health = 0.0
		said.emit("You died of %s." % by if by != "drowning" else "You drowned.")
		_wake()


## Death costs the bag: the castaway comes to on the last safe beach.
func _wake() -> void:
	if boat:
		leave()
	bag.clear()
	health = 60.0
	food = 45.0
	warmth = 60.0
	stamina = 60.0
	soaked = 0.0
	position = crafting.home
	velocity = Vector3.ZERO


## One use of what is in the hand.
func swing() -> void:
	if _swing > 0.05 or boat or swimming:
		return
	if not has("axe"):
		return
	if stamina < 6.0:
		said.emit("Too tired.")
		return
	_swing = 1.0
	stamina -= 5.0
	var tree: Variant = woods.aimed(camera.global_position, eye_forward())
	if tree != null:
		landscape.sounds.chop()
		woods.strike(tree, position)


## What the action key would do here: a text, and an action when there is one.
func offer() -> Dictionary:
	if boat:
		return {text = "Leave the boat", act = leave}
	var cell: Variant = gathering.aimed(camera.global_position, eye_forward())
	if cell != null:
		var kind := gathering.kind_of(cell)
		return {text = "Take: %s" % Items.ALL[kind].name.to_lower(), act = func() -> void:
			gain(gathering.take(cell), 2 if kind == "fibre" else 3 if kind == "berries" else 1)
			landscape.sounds.pick()}
	var near := crafting.boat_near(position)
	if near:
		return {text = "Board: %s" % Boat.KINDS[near.kind].name.to_lower(), act = board.bind(near)}
	if crafting.sheltered(position):
		return {text = "Sleep until morning", act = crafting.sleep}
	var tree: Variant = woods.aimed(camera.global_position, eye_forward()) if not swimming else null
	if tree != null:
		var s := landscape.world.species(landscape.world.tree_species(int(tree.w)))
		var hint := "" if has("axe") else " (needs an axe)"
		return {text = "%s, %s — %.0f m, %.0f cm%s" % [s.name, s.latin, tree.z, woods.diameter(int(tree.w), tree.z) * 100.0, hint]}
	return {}


func eat(key: String) -> void:
	var value: float = Items.ALL[key].get("food", 0.0)
	if value > 0.0 and has(key):
		gain(key, -1)
		food = minf(food + value, 100.0)
