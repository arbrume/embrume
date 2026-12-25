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
## How deer move, for `FourLegs`: they walk, trot and gallop, by eye within what is known of hoofed animals.
const BUILD := {
	gaits = [
		{upto = 1.75, beats = [0.0, 0.23, 0.5, 0.73], time = [1.42, -0.27], ground = [0.69, -0.045],
			lift = 0.10, crouch = 0.034, bob = 0.010, sway = 0.016, heel = 0.75, bob_at = 0.30, narrow = 0.25},
		{upto = 4.8, beats = [0.0, 0.5, 0.5, 0.0], time = [0.80, -0.045], ground = [0.50, -0.022],
			lift = 0.15, crouch = 0.045, bob = 0.022, sway = 0.005, heel = 0.9, bob_at = 0.21, narrow = 0.45},
		{upto = 99.0, beats = [0.0, 0.54, 0.09, 0.64], time = [0.56, -0.009], ground = [0.36, -0.011],
			lift = 0.24, crouch = 0.080, bob = 0.070, rock = 0.11, flex = 0.30, heel = 1.0, narrow = 0.5},
	],
	toe_hind = Vector3(0, -0.12, -0.05), toe_fore = Vector3(0, -0.12, -0.05),
	sweep = 0.95, lead_hind = 0.40, lead_fore = 0.48, fold_hind = 0.75, spring_hind = 2.6, fold_fore = -1.45, stoop = 0.13, lie = 0.62, girth = 0.24, nod = 1.6, tail = 1.9,
	neck = {rest = [-0.16, 0.02, 0.10], alert = [0.26, 0.10, -0.24], run = [-0.22, -0.10, 0.22]},
	crop = 0.30, face = -0.72, mouth = Vector3(0, -0.12, -0.33),
}

static var _scene: PackedScene
static var _coats := {}

var kind := ""
var stag := false
## Tells the herd of a blow: its amount, and the place it came from.
var answer := Callable()

var mover := FourLegs.new()


## `land` tells the height of the ground, see `FourLegs`.
func setup(which: String, male: bool, land: Object) -> void:
	kind = which
	var look: Dictionary = ALL[kind]
	stag = male
	if _scene == null:
		_scene = load("res://animals/deer.glb")
	var model: Node3D = _scene.instantiate()
	add_child(model)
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
	# Hinds are a little smaller than stags.
	scale = Vector3.ONE * look.size / TALL * (1.0 if male else 0.88)
	mover.setup(model.find_children("*", "Skeleton3D")[0], BUILD, scale.y, land)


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


## Moves on by `delta` seconds to a place and a yaw; `mood` is that of `Herds`, or "dead".
func pose(delta: float, at: Vector3, yaw: float, mood: String) -> void:
	mover.graze = float(mood == "graze" and mover.pace < 0.5)
	mover.alert = float(mood == "alert" or mood == "flee")
	mover.flag = float(mood == "flee")
	mover.low = float(mood == "rest")
	if mood == "dead":
		mover.fallen = move_toward(mover.fallen, 1.0, delta * 1.25)
		mover.look = null
	mover.advance(delta, at, yaw)
	global_transform = Transform3D(Basis(Vector3.UP, yaw).scaled(scale), at)
