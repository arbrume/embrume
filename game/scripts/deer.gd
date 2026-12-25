## A deer: its look by species, and its movements, made bone by bone.
class_name Deer
extends Node3D

## `size` is the height at the shoulder in meters, `herd` how many go together, `antlers` those
## of the males (of all for reindeer), `meat` portions of venison. `biomes` with their weights.
const ALL := {
	"red_deer": {name = "Red deer", latin = "Cervus elaphus", size = 1.2, herd = [2, 6], antlers = "red", meat = 16,
		biomes = {"TemperateForest": 1.0, "TemperateRainforest": 0.8, "Boreal": 0.35, "Mediterranean": 0.3},
		coat = Color(0.41, 0.29, 0.21), belly = Color(0.58, 0.50, 0.40), neck = Color(0.35, 0.26, 0.19), rump = Color(0.80, 0.64, 0.42), legs = Color(0.32, 0.25, 0.19)},
	"roe_deer": {name = "Roe deer", latin = "Capreolus capreolus", size = 0.68, herd = [1, 3], antlers = "roe", meat = 5,
		biomes = {"TemperateForest": 0.9, "Mediterranean": 0.4, "Steppe": 0.25, "Boreal": 0.25},
		coat = Color(0.51, 0.34, 0.23), belly = Color(0.69, 0.59, 0.48), neck = Color(0.48, 0.34, 0.24), rump = Color(0.92, 0.88, 0.78), legs = Color(0.46, 0.33, 0.24)},
	"fallow_deer": {name = "Fallow deer", latin = "Dama dama", size = 0.88, herd = [3, 7], antlers = "fallow", meat = 8, spots = 1.0,
		biomes = {"Mediterranean": 1.0, "Steppe": 0.15},
		coat = Color(0.50, 0.36, 0.25), belly = Color(0.78, 0.72, 0.61), neck = Color(0.49, 0.36, 0.26), rump = Color(0.93, 0.90, 0.82), legs = Color(0.53, 0.43, 0.33)},
	"reindeer": {name = "Reindeer", latin = "Rangifer tarandus", size = 1.08, herd = [4, 9], antlers = "reindeer", meat = 12, both = true,
		biomes = {"Tundra": 1.0, "Boreal": 0.6},
		coat = Color(0.32, 0.28, 0.24), belly = Color(0.64, 0.62, 0.57), neck = Color(0.68, 0.66, 0.61), rump = Color(0.86, 0.83, 0.77), legs = Color(0.22, 0.18, 0.16)},
	"white_tailed_deer": {name = "White-tailed deer", latin = "Odocoileus virginianus", size = 0.86, herd = [1, 4], antlers = "white_tailed", meat = 7,
		biomes = {"TropicalDryForest": 1.0, "Savanna": 0.25},
		coat = Color(0.46, 0.35, 0.26), belly = Color(0.83, 0.81, 0.76), neck = Color(0.47, 0.36, 0.27), rump = Color(0.92, 0.90, 0.85), legs = Color(0.44, 0.34, 0.25)},
}
## Height at the shoulder of the model.
const TALL := 1.2
## Meters per second from which a deer trots, and gallops, times the root of its size.
const TROT := 1.9
const GALLOP := 5.5
## Moment of each foot in a stride, in the order of `LEGS`, by gait.
const LEGS: Array[String] = ["hind_l", "fore_l", "hind_r", "fore_r"]
const BEATS := {walk = [0.0, 0.25, 0.5, 0.75], trot = [0.0, 0.5, 0.5, 0.0], gallop = [0.0, 0.52, 0.1, 0.62]}

static var _scene: PackedScene
static var _coats := {}

var kind := ""
var stag := false
## Tells the herd of a blow: its amount, and the place it came from.
var answer := Callable()

var _skeleton: Skeleton3D
var _bones := {}
var _rest := {}
var _phase := randf()
## How far the head is down to graze, up to listen, and how much it chews or turns.
var _down := 0.0
var _up := 0.0
var _clock := randf() * 100.0
var _fall := 0.0


func setup(which: String, male: bool) -> void:
	kind = which
	var look: Dictionary = ALL[kind]
	stag = male
	if _scene == null:
		_scene = load("res://animals/deer.glb")
	var model: Node3D = _scene.instantiate()
	add_child(model)
	_skeleton = model.find_children("*", "Skeleton3D")[0]
	var antlers: String = look.antlers if male or look.has("both") else ""
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D"):
		mesh.extra_cull_margin = 0.6
		mesh.visibility_range_end = 320.0
		if mesh.name == "body":
			mesh.material_override = _coat(kind)
		elif mesh.name == antlers:
			mesh.material_override = _horn()
			mesh.visibility_range_end = 150.0
		else:
			mesh.queue_free()
	for k in _skeleton.get_bone_count():
		var name := _skeleton.get_bone_name(k)
		_bones[name] = k
		_rest[name] = _skeleton.get_bone_rest(k).origin
	# Hinds are a little smaller than stags.
	scale = Vector3.ONE * look.size / TALL * (1.0 if male else 0.88)
	pose(0.0, 0.0, "stand")


func struck(amount: float, from: Vector3) -> void:
	answer.call(amount, from)


## The middle of the chest, and its radius.
func middle() -> Vector3:
	return global_position + Vector3(0, 0.95 * scale.y, 0)


func girth() -> float:
	return 0.42 * scale.y


static func _coat(which: String) -> ShaderMaterial:
	if not _coats.has(which):
		var material := ShaderMaterial.new()
		material.shader = load("res://shaders/fur.gdshader")
		for part: String in ["coat", "belly", "neck", "rump", "legs"]:
			material.set_shader_parameter(part, ALL[which][part])
		material.set_shader_parameter("spots", ALL[which].get("spots", 0.0))
		_coats[which] = material
	return _coats[which]


static func _horn() -> Material:
	if not _coats.has("horn"):
		_coats["horn"] = Landscape.plain(Color(0.42, 0.32, 0.22), 0.75)
	return _coats["horn"]


func _turn(bone: String, pitch: float, yaw := 0.0) -> void:
	_skeleton.set_bone_pose_rotation(_bones[bone], Quaternion.from_euler(Vector3(pitch, yaw, 0)))


## Moves the body on by `delta` seconds at `speed`; `mood` is "graze", "stand", "alert" or "dead".
func pose(delta: float, speed: float, mood: String) -> void:
	_clock += delta
	_down = move_toward(_down, 1.0 if mood == "graze" and speed < 0.6 else 0.0, delta * (0.9 if mood == "graze" else 2.6))
	_up = move_toward(_up, 1.0 if mood == "alert" or speed > 2.0 else 0.0, delta * 2.5)
	if mood == "dead":
		_fall = move_toward(_fall, 1.0, delta * 1.6)
	var root := sqrt(scale.y)
	var gait := "walk" if speed < TROT * root else "trot" if speed < GALLOP * root else "gallop"
	var period: float = {walk = lerpf(1.35, 0.9, clampf(speed / (TROT * root), 0.0, 1.0)), trot = 0.62, gallop = 0.46}[gait] * root
	var on_ground: float = {walk = 0.62, trot = 0.45, gallop = 0.30}[gait]
	if speed > 0.05:
		_phase = fposmod(_phase + delta / period, 1.0)
	# Half the angle that a leg sweeps while its hoof holds the ground.
	var sweep := asin(clampf(speed * on_ground * period / (2.0 * 0.95 * scale.y), 0.0, 0.62))
	var lift: float = clampf(speed / 0.6, 0.0, 1.0) * {walk = 0.55, trot = 0.95, gallop = 1.25}[gait]
	var bound := sin(_phase * TAU) if gait == "gallop" else 0.0
	for k in 4:
		var leg := LEGS[k]
		var t := fposmod(_phase + BEATS[gait][k], 1.0)
		var swing := 0.0
		var bend := 0.0
		if t < on_ground:
			swing = lerpf(sweep, -sweep, t / on_ground)
		else:
			var s := (t - on_ground) / (1.0 - on_ground)
			swing = lerpf(-sweep, sweep, smoothstep(0.0, 1.0, s))
			bend = sin(PI * s) * lift
		var side := leg.right(2)
		if leg.begins_with("fore"):
			# To reach the grass, the forelegs spread and the shoulders come down.
			var spread := 0.16 * _down * (1.0 if side == "_l" else -0.6)
			_turn("fore1" + side, swing - 0.35 * bend + spread)
			_turn("fore2" + side, 1.15 * bend)
			_turn("fore3" + side, -1.75 * bend)
			_turn("fore4" + side, -0.5 * bend + 0.35 * clampf(-swing, 0.0, 1.0))
		else:
			_turn("hind1" + side, swing + 0.45 * bend)
			_turn("hind2" + side, -1.0 * bend)
			_turn("hind3" + side, 0.95 * bend)
			_turn("hind4" + side, -0.7 * bend + 0.35 * clampf(-swing, 0.0, 1.0))
	var walk := sin(_phase * TAU * 2.0) * clampf(speed, 0.0, 1.0) * 0.03
	var look := sin(_clock * 0.31) * sin(_clock * 0.13) * (0.5 if mood == "alert" else 0.25) * (1.0 - _down)
	var chew := sin(_clock * 7.0) * 0.03 * _down * float(sin(_clock * 0.9) > 0.0)
	_turn("spine", 0.16 * bound)
	_turn("chest", -0.16 * bound - 0.10 * _down)
	_turn("neck1", -1.02 * _down + 0.10 * _up + walk - 0.12 * bound - 0.12 * clampf(speed / 6.0, 0.0, 1.0), look * 0.4)
	_turn("neck2", -0.72 * _down + 0.10 * _up - walk, look * 0.6)
	_turn("head", 0.62 * _down - 0.18 * _up + chew + 0.10 * clampf(speed / 6.0, 0.0, 1.0), look * 0.4)
	for side: String in ["_l", "_r"]:
		var flick := pow(maxf(sin(_clock * 1.7 + (2.0 if side == "_l" else 0.0)), 0.0), 24.0)
		_turn("ear" + side, 0.0, (0.5 * _up - 0.7 * flick) * (1.0 if side == "_l" else -1.0))
	_turn("tail", (0.9 if speed > 3.0 else 0.0) + 0.5 * pow(maxf(sin(_clock * 2.3), 0.0), 30.0))
	var hop := 0.10 * maxf(bound, 0.0) + (0.03 * absf(sin(_phase * TAU)) if gait == "trot" and speed > 0.5 else 0.0)
	_skeleton.set_bone_pose_position(_bones.pelvis, _rest.pelvis + Vector3(0, hop - 0.05 * _down, 0))
	if _fall > 0.0:
		var over := _fall * _fall
		_skeleton.rotation.z = over * 1.45
		_skeleton.position = Vector3(over * 0.35, over * 0.17, 0)
		_turn("neck1", -0.5 * over)
