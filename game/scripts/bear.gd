## A bear, or another furry beast (`Beasts`): its look, its paces and its actions. What it wants is
## decided elsewhere (`Bears`, `GreatBear`, `Hunters`).
class_name Bear
extends Node3D

## `size` is the height at the shoulder in meters, `mass` in kg, `meat` and `fat` in portions.
const ALL := {
	"black_bear": {name = "Black bear", latin = "Ursus americanus", size = 0.9, mass = 110.0, meat = 22, hides = 2, fat = 3,
		coat = Color(0.175, 0.158, 0.150), tips = Color(0.300, 0.255, 0.225), muzzle = Color(0.40, 0.345, 0.29), legs = Color(0.150, 0.138, 0.132)},
	"great_bear": {name = "Great bear", latin = "Ursus", size = 1.75, mass = 900.0, meat = 90, hides = 6, fat = 8, slow = 1.4,
		coat = Color(0.285, 0.220, 0.170), tips = Color(0.50, 0.405, 0.31), muzzle = Color(0.62, 0.56, 0.48), legs = Color(0.190, 0.150, 0.125), grey = 0.8,
		scars = [
			[Vector3(0.05, 0.875, -0.90), Vector3(0.085, 0.79, -0.985), 0.016], [Vector3(-0.21, 0.80, -0.44), Vector3(-0.27, 0.56, -0.30), 0.034],
			[Vector3(-0.21, 0.80, -0.37), Vector3(-0.27, 0.58, -0.22), 0.029], [Vector3(-0.21, 0.79, -0.30), Vector3(-0.27, 0.62, -0.15), 0.024],
			[Vector3(0.24, 0.62, 0.32), Vector3(0.20, 0.78, 0.52), 0.034]]},
}
## Height at the shoulder of the model.
const TALL := 0.9
## How bears move, for `FourLegs`. Walk, running walk and canter follow the measures of grizzly bears by
## Shine (2015): bears do not trot. The gallop is set by eye.
const BUILD := {
	gaits = [
		{name = "walk", upto = 2.0, beats = [0.0, 0.20, 0.5, 0.70], time = [1.70, -0.45], ground = [0.76, -0.12],
			lift = 0.085, crouch = 0.018, bob = 0.010, sway = 0.034, heel = 0.55, bob_at = 0.30, narrow = 0.28},
		{name = "amble", upto = 3.0, beats = [0.0, 0.20, 0.5, 0.70], time = [1.10, -0.15], ground = [0.63, -0.07],
			lift = 0.11, crouch = 0.030, bob = 0.014, sway = 0.028, heel = 0.75, bob_at = 0.22, narrow = 0.35},
		{name = "canter", upto = 4.4, beats = [0.0, 0.30, 0.27, 0.58], time = [1.0, -0.13], ground = [0.37, 0.0083],
			lift = 0.14, crouch = 0.045, bob = 0.045, rock = 0.10, flex = 0.22, heel = 0.9, narrow = 0.35},
		{name = "gallop", upto = 99.0, beats = [0.0, 0.50, 0.13, 0.63], time = [0.56, -0.009], ground = [0.36, -0.011],
			lift = 0.17, crouch = 0.055, bob = 0.060, rock = 0.13, flex = 0.42, heel = 1.0, narrow = 0.4},
	],
	toe_hind = Vector3(0, -0.105, -0.15), toe_fore = Vector3(0, -0.095, -0.09),
	sweep = 0.84, lead_hind = 0.40, lead_fore = 0.50, fold_hind = 0.0, spring_hind = 0.0, fold_fore = 0.0, stoop = 0.09, lie = 0.40, girth = 0.26, nod = 1.2, tail = 0.3,
	neck = {rest = [-0.30, -0.14, 0.16], alert = [0.62, 0.22, -0.28], run = [0.20, 0.08, -0.12]},
	crop = 0.20, face = -0.55, mouth = Vector3(0, -0.06, -0.26), bite = 0.16, straddle = 0.6, upright = 1.22, tiptoe = 0.06,
}
## Actions: for each value of the body its keys of [second, value], smooth in between. The clock waits at
## `hold` until `release` is called, or goes round between the two of `loop`. `hits` is when a blow lands.
## `rise` stands up, `paw_l` and `paw_r` are where a paw goes from its shoulder (outward, up, back; in
## lengths of the leg) and `paw_lw`, `paw_rw` how much; the others turn or move body, neck and head.
const ACTS := {
	"smell": {time = 3.2, keys = {neck = [[0, 0], [0.6, 0.42], [2.6, 0.42], [3.2, 0]], muzzle = [[0, 0], [0.7, 0.10], [1.0, 0.24], [1.3, 0.10], [1.6, 0.24], [1.9, 0.10], [2.3, 0.22], [3.2, 0]],
		head_yaw = [[0, 0], [1.0, 0.35], [2.2, -0.35], [3.2, 0]]}},
	"stand": {time = 3.4, hold = 1.7, keys = {rise = [[0, 0], [0.35, 0.04], [1.5, 1.0], [2.0, 1.0], [3.2, 0]], height = [[0, 0], [0.35, -0.07], [0.9, 0], [3.0, 0], [3.2, -0.05], [3.4, 0]],
		neck = [[0, 0], [1.5, -0.42], [2.0, -0.42], [3.2, 0]], muzzle = [[0, 0], [1.5, -0.30], [2.0, -0.30], [3.2, 0]]}},
	"eat": {time = 3.0, loop = [0.6, 2.7], keys = {jaw = [[0, 0], [0.3, 0.35], [0.6, 0.05], [0.8, 0.22], [1.0, 0.03], [1.2, 0.22], [1.4, 0.03], [1.7, 0.30], [2.1, 0.02], [2.3, 0.2], [2.5, 0.03], [2.7, 0.05], [3.0, 0]],
		lick = [[0, 0], [0.6, 0.02], [1.4, 0.03], [1.7, 0.16], [2.2, 0.12], [2.7, 0.02], [3.0, 0]], head_yaw = [[0, 0], [1.5, 0], [1.8, 0.2], [2.0, -0.2], [2.3, 0], [3.0, 0]],
		paw_r = [[0, Vector3(0.0, -0.93, -0.35)], [3.0, Vector3(0.0, -0.93, -0.35)]], paw_rw = [[0, 0], [0.5, 1], [2.7, 1], [3.0, 0]], wrist = [[0, 0.1]]}},
	"huff": {time = 1.1, keys = {jaw = [[0, 0], [0.10, 0.28], [0.18, 0.0], [0.32, 0.30], [0.40, 0.0], [0.58, 0.26], [0.68, 0.0], [1.1, 0]], neck = [[0, 0], [0.15, -0.14], [0.8, -0.10], [1.1, 0]],
		pitch = [[0, 0], [0.12, -0.03], [0.3, 0.02], [1.1, 0]]}},
	"pound": {time = 1.0, hits = [0.42, 0.55], keys = {pitch = [[0, 0], [0.28, 0.20], [0.46, -0.09], [0.7, 0.0], [1.0, 0]], height = [[0, 0], [0.28, 0.04], [0.48, -0.07], [1.0, 0]],
		paw_l = [[0, Vector3(0, -0.6, -0.55)]], paw_r = [[0, Vector3(0, -0.6, -0.55)]], paw_lw = [[0, 0], [0.22, 1], [0.34, 1], [0.44, 0]], paw_rw = [[0, 0], [0.22, 1], [0.34, 1], [0.44, 0]],
		neck = [[0, 0], [0.28, 0.12], [0.5, -0.25], [1.0, 0]], jaw = [[0, 0], [0.3, 0.3], [0.6, 0.1], [1.0, 0]]}},
	"ready": {time = 1.5, keys = {neck = [[0, 0], [0.35, -0.42], [1.3, -0.40], [1.5, 0]], muzzle = [[0, 0], [0.35, 0.25], [1.5, 0]], pitch = [[0, 0], [0.4, -0.07], [1.5, 0]], height = [[0, 0], [0.4, -0.05], [1.3, -0.07], [1.5, 0]],
		forward = [[0, 0], [1.2, -0.08], [1.5, 0]], jaw = [[0, 0], [0.4, 0.25], [1.5, 0]], wrist = [[0, 0.3]], paw_rw = [[0, 0], [0.2, 1], [1.2, 1], [1.4, 0]],
		paw_r = [[0, Vector3(0, -0.85, -0.45)], [0.3, Vector3(0, -0.82, -0.50)], [0.55, Vector3(0, -0.97, 0.20)], [0.75, Vector3(0, -0.82, -0.50)], [1.0, Vector3(0, -0.97, 0.20)], [1.2, Vector3(0, -0.85, -0.2)]]}},
	"swipe": {time = 1.05, hits = [0.44, 0.58], keys = {
		paw_r = [[0, Vector3(0.1, -0.6, -0.3)], [0.34, Vector3(1.0, 0.12, -0.05)], [0.46, Vector3(0.45, 0.02, -0.95)], [0.58, Vector3(-0.85, -0.30, -0.80)], [0.8, Vector3(-0.4, -0.75, -0.45)]],
		paw_rw = [[0, 0], [0.16, 1], [0.74, 1], [0.90, 0]], twist = [[0, 0], [0.34, -0.26], [0.56, 0.30], [1.05, 0]], roll = [[0, 0], [0.34, 0.10], [0.56, -0.09], [1.05, 0]],
		pitch = [[0, 0], [0.34, 0.10], [0.6, 0.02], [1.05, 0]], head_yaw = [[0, 0], [0.34, 0.25], [0.6, -0.15], [1.05, 0]], forward = [[0, 0], [0.34, -0.05], [0.56, 0.10], [1.05, 0]],
		jaw = [[0, 0], [0.3, 0.45], [0.7, 0.3], [1.05, 0]], wrist = [[0, 0.2], [0.34, -0.5], [0.58, 0.5]]}},
	"flinch": {time = 0.7, keys = {height = [[0, 0], [0.12, -0.06], [0.7, 0]], curl = [[0, 0], [0.12, 0.30], [0.7, 0]], roll = [[0, 0], [0.12, 0.10], [0.7, 0]], jaw = [[0, 0], [0.12, 0.5], [0.6, 0]],
		neck = [[0, 0], [0.12, 0.2], [0.7, 0]]}},
	"shake": {time = 1.5, keys = {roll = [[0, 0], [0.2, 0.13], [0.33, -0.13], [0.46, 0.13], [0.59, -0.13], [0.72, 0.12], [0.85, -0.10], [0.98, 0.07], [1.1, -0.04], [1.5, 0]],
		head_roll = [[0, 0], [0.12, -0.4], [0.25, 0.45], [0.38, -0.45], [0.51, 0.45], [0.64, -0.4], [0.77, 0.3], [0.9, -0.2], [1.5, 0]], height = [[0, 0], [0.2, -0.03], [1.0, -0.03], [1.5, 0]]}},
	"roar": {time = 2.6, keys = {neck = [[0, 0], [0.5, -0.20], [0.9, 0.34], [2.0, 0.30], [2.6, 0]], jaw = [[0, 0], [0.6, 0.08], [0.9, 0.80], [1.9, 0.72], [2.3, 0.1], [2.6, 0]],
		head_yaw = [[0, 0], [0.9, 0], [1.1, 0.25], [1.4, -0.25], [1.7, 0.22], [2.0, -0.1], [2.6, 0]], head_roll = [[0, 0], [0.9, 0], [1.15, 0.15], [1.45, -0.15], [1.75, 0.1], [2.1, 0]],
		height = [[0, 0], [0.5, -0.07], [0.9, -0.03], [2.0, -0.03], [2.6, 0]], pitch = [[0, 0], [0.5, -0.06], [0.9, 0.05], [2.0, 0.05], [2.6, 0]], forward = [[0, 0], [0.5, -0.05], [0.9, 0.07], [2.0, 0.07], [2.6, 0]]}},
	"slam": {time = 3.3, hits = [1.86, 2.02], keys = {rise = [[0, 0], [0.4, 0.03], [1.15, 1.0], [1.62, 1.06], [1.90, 0.0]], height = [[0, 0], [0.4, -0.10], [1.0, 0], [1.75, 0], [1.96, -0.17], [2.5, -0.10], [3.3, 0]],
		pitch = [[0, 0], [1.85, 0], [1.96, -0.12], [2.5, -0.05], [3.3, 0]], forward = [[0, 0], [1.6, 0], [1.96, 0.16], [2.7, 0.10], [3.3, 0]],
		neck = [[0, 0], [1.1, -0.15], [1.6, 0.10], [1.96, -0.35], [3.3, 0]], muzzle = [[0, 0], [1.1, -0.30], [1.9, 0], [3.3, 0]], jaw = [[0, 0], [0.7, 0.1], [1.1, 0.75], [1.7, 0.7], [2.1, 0.15], [3.3, 0]],
		paw_l = [[0, Vector3(0.2, -0.6, -0.4)], [1.1, Vector3(0.5, 0.30, -0.65)], [1.62, Vector3(0.45, 0.62, -0.50)], [1.86, Vector3(0.1, -0.55, -0.85)]],
		paw_r = [[0, Vector3(0.2, -0.6, -0.4)], [1.1, Vector3(0.5, 0.30, -0.65)], [1.62, Vector3(0.45, 0.62, -0.50)], [1.86, Vector3(0.1, -0.55, -0.85)]],
		paw_lw = [[0, 0], [0.55, 0], [1.0, 1], [1.84, 1], [1.92, 0]], paw_rw = [[0, 0], [0.55, 0], [1.0, 1], [1.84, 1], [1.92, 0]], wrist = [[0, 0.3], [1.6, -0.5], [1.9, 0.1]]}},
	"stagger": {time = 2.8, keys = {aside = [[0, 0], [0.25, 0.13], [0.8, -0.10], [1.4, 0.05], [2.0, 0]], roll = [[0, 0], [0.25, -0.17], [0.8, 0.14], [1.4, -0.06], [2.2, 0]],
		height = [[0, 0], [0.3, -0.13], [1.0, -0.10], [1.7, -0.14], [2.8, 0]], pitch = [[0, 0], [0.4, -0.10], [1.8, -0.07], [2.8, 0]], neck = [[0, 0], [0.2, 0.25], [0.7, -0.40], [2.0, -0.45], [2.8, 0]],
		head_yaw = [[0, 0], [0.2, 0.5], [0.7, -0.3], [1.5, 0.3], [2.0, -0.35], [2.3, 0.3], [2.8, 0]], jaw = [[0, 0], [0.15, 0.6], [0.6, 0.2], [2.4, 0.15], [2.8, 0]]}},
}
## Layers of the coat: how many, up to which distance.
const LAYERS := [[12, 11.0], [6, 30.0], [0, INF]]

static var _scenes := {}
static var _coats := {}

var kind := ""
var mover := FourLegs.new()
## Tells whoever leads the bear of a blow: its amount, and the place it came from.
var answer := Callable()
## The action under way, and its second.
var act := ""
var moment := 0.0

var _held := false
var _fur: Array[MeshInstance3D] = []
var _layers := -1


## `land` tells the height of the ground, see `FourLegs`.
func setup(which: String, land: Object) -> void:
	kind = which
	if not _scenes.has(kind):
		_scenes[kind] = load("res://animals/%s.glb" % kind)
	var model: Node3D = _scenes[kind].instantiate()
	add_child(model)
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D"):
		mesh.extra_cull_margin = 1.0
		mesh.visibility_range_end = 400.0
		if mesh.name == "bare":
			mesh.material_override = _coat(kind, 0)
			mesh.visibility_range_end = 60.0
		else:
			_fur.append(mesh)
	scale = Vector3.ONE * look().size / look().get("tall", TALL)
	mover.setup(model.find_children("*", "Skeleton3D")[0], Beasts.BUILDS.get(kind, BUILD), scale.y, land)
	comb(0.0)


## Its entry in the tables.
func look() -> Dictionary:
	return ALL[kind] if ALL.has(kind) else Beasts.ALL[kind]


func acts() -> Dictionary:
	return ACTS if ACTS.has(act) or not Beasts.ACTS.has(act) else Beasts.ACTS


## The coat with a number of layers, each a pass over the one below.
static func _coat(which: String, layers: int) -> ShaderMaterial:
	var name := "%s %d" % [which, layers]
	if _coats.has(name):
		return _coats[name]
	var look: Dictionary = ALL[which] if ALL.has(which) else Beasts.ALL[which]
	var above: ShaderMaterial = null
	for k in range(layers, -1, -1):
		var material := ShaderMaterial.new()
		material.shader = load("res://shaders/pelt.gdshader")
		for part: String in ["coat", "tips", "muzzle", "legs"]:
			material.set_shader_parameter(part, look[part])
		material.set_shader_parameter("grey", look.get("grey", 0.0))
		material.set_shader_parameter("spots", look.get("spots", 0.0))
		material.set_shader_parameter("hair", look.get("hair", 0.042))
		material.set_shader_parameter("shell", float(k) / maxi(layers, 1))
		var from: Array[Vector4] = []
		var to: Array[Vector4] = []
		for n in 5:
			var scars: Array = look.get("scars", [])
			var scar: Array = scars[n] if n < scars.size() else [Vector3.ZERO, Vector3.ZERO, 0.0]
			from.append(Vector4(scar[0].x, scar[0].y, scar[0].z, scar[2]))
			to.append(Vector4(scar[1].x, scar[1].y, scar[1].z, scar[2]))
		material.set_shader_parameter("scar_from", from)
		material.set_shader_parameter("scar_to", to)
		material.next_pass = above
		above = material
	_coats[name] = above
	return above


## Gives the coat as many layers as show from `far` meters away.
func comb(far: float) -> void:
	for step: Array in LAYERS:
		if far / scale.y <= step[1]:
			if step[0] != _layers:
				_layers = step[0]
				for mesh in _fur:
					mesh.material_override = _coat(kind, _layers)
			return


func struck(amount: float, from: Vector3) -> void:
	if answer.is_valid():
		answer.call(amount, from)


## The middle of the chest, and its radius.
func middle() -> Vector3:
	return global_position + Vector3(0, look().get("chest", 0.62) * scale.y, 0) - global_basis.z.normalized() * 0.15 * scale.y


func girth() -> float:
	return look().get("girth", 0.42) * scale.y


func perform(name: String) -> void:
	act = name
	moment = 0.0
	_held = acts()[name].has("hold") or acts()[name].has("loop")


## Lets an action that waits or goes round come to its end.
func release() -> void:
	_held = false


func busy() -> bool:
	return act != ""


## Whether the blow of the action lands now.
func hits() -> bool:
	return act != "" and acts()[act].has("hits") and moment >= acts()[act].hits[0] and moment <= acts()[act].hits[1]


static func _value(keys: Array, t: float) -> Variant:
	if t <= keys[0][0]:
		return keys[0][1]
	for k in range(1, keys.size()):
		if t < keys[k][0]:
			var share := smoothstep(0.0, 1.0, (t - keys[k - 1][0]) / (keys[k][0] - keys[k - 1][0]))
			if keys[k][1] is Vector3:
				return keys[k - 1][1].lerp(keys[k][1], share)
			return lerpf(keys[k - 1][1], keys[k][1], share)
	return keys[-1][1]


## Moves on by `delta` seconds to a place and a yaw; `mood` is that of `Bears`, or "dead".
func pose(delta: float, at: Vector3, yaw: float, mood: String) -> void:
	mover.act.clear()
	if act != "" and mood != "dead":
		var what: Dictionary = acts()[act]
		moment += delta / look().get("slow", 1.0)
		if _held and what.has("hold"):
			moment = minf(moment, what.hold)
		elif _held and moment > what.loop[1]:
			moment -= what.loop[1] - what.loop[0]
		for part: String in what.keys:
			mover.act[part] = _value(what.keys[part], moment)
		if moment >= what.time:
			act = ""
	mover.graze = float(mood == "eat" or mood == "sniff")
	mover.alert = float(mood == "alert" or mood == "bluff" or mood == "stalk")
	mover.anger = float(mood == "attack" or mood == "flee")
	mover.low = 1.0 if mood == "rest" else 0.42 if mood == "stalk" else 0.0
	if mood == "dead":
		mover.fallen = move_toward(mover.fallen, 1.0, delta * 1.1 / sqrt(scale.y))
		mover.look = null
	mover.advance(delta, at, yaw)
	global_transform = Transform3D(Basis(Vector3.UP, yaw).scaled(scale), at)
