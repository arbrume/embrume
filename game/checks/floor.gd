## Rocks, stumps, fallen trunks and mushrooms: finds some of every kind, checks that they lie on the ground
## and stop or carry a walker, and takes a picture of each with `--pictures=FOLDER`.
##
## Run with `-- --new --script=res://checks/floor.gd`.
extends Node

const KINDS: Array[String] = ["boulder", "block", "slab", "cobble", "stump", "stump_conifer", "log", "log_conifer", "log_birch"]
const MUSHROOMS: Array[String] = ["bolete", "fly_agaric", "chanterelle", "bonnet"]

var _main: Node
var _folder := ""
var _failures := 0


func run(main: Node) -> void:
	_main = main
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--pictures="):
			_folder = argument.trim_prefix("--pictures=")
	main.playing = false
	main.hud.visible = false
	main.sky.speed = 0.0
	main.sky.hours = 11.0
	main.player.visible = false
	main.player.put_away()
	var found := _find()
	for kind in KINDS + MUSHROOMS:
		var all: Array = found.get(kind, [])
		_say(all.size() >= 3, "%s: %d found" % [kind, all.size()])
	_look_up(found)
	_walk(found)
	if _folder:
		for kind in KINDS + MUSHROOMS:
			var all: Array = found.get(kind, []).slice(0, 60)
			all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _leaves(a) < _leaves(b))
			for k in mini(2, all.size()):
				await _picture(all[k], "%s_%d" % [kind, k])
	print("floor: %s" % ("all good" if _failures == 0 else "%d failures" % _failures))
	get_tree().quit(mini(_failures, 1))


## Things of every kind, from places drawn over the land.
func _find() -> Dictionary:
	var random := RandomNumberGenerator.new()
	random.seed = 6
	var found := {}
	for k in 700:
		var x := random.randf_range(-12900, 12900)
		var z := random.randf_range(-7000, 7000)
		if _main.world.height(x, z) < 1.0:
			continue
		for t: Dictionary in _main.landscape.forest.things(Vector3(x, _main.world.height(x, z), z), 40.0):
			if not found.has(t.what):
				found[t.what] = []
			found[t.what].append(t)
	return found


## The model told for a thing is one of its kind in `flora.json`.
func _look_up(found: Dictionary) -> void:
	var models: Array = JSON.parse_string(FileAccess.get_file_as_string(_main.data + "/flora/flora.json")).models
	var wrong := 0
	for kind: String in found:
		wrong += found[kind].filter(func(t: Dictionary) -> bool: return models[t.model].key != kind).size()
	_say(wrong == 0, "%d things with a model of another kind" % wrong)


## A walker crosses things of every kind from four sides.
func _walk(found: Dictionary) -> void:
	var forest: EmbrumeForest = _main.landscape.forest
	var over := 0
	var stopped := 0
	var steepest := 0.0
	for kind in KINDS:
		for t: Dictionary in found.get(kind, []).slice(0, 12):
			for side in 4:
				var way := Vector3.FORWARD.rotated(Vector3.UP, side * PI * 0.5)
				var at: Vector3 = t.place - way * (t.size + 2.0)
				at.y = _main.world.height(at.x, at.z)
				for step in int((t.size + 2.0) * 2.0 / 0.06):
					var next: Vector3 = forest.stand(at + way * 0.06)
					var slope: float = _main.world.height(next.x, next.z) - _main.world.height(at.x, at.z)
					steepest = maxf(steepest, next.y - at.y - maxf(slope, 0.0))
					at = next
				if (at - t.place).dot(way) > 0.5 * t.size:
					over += 1
				else:
					stopped += 1
	_say(over > 0 and stopped > 0, "%d ways over or around, %d stopped" % [over, stopped])
	_say(steepest <= 0.46, "highest step %.2f m" % steepest)


## Trees whose leaves may hide a thing.
func _leaves(t: Dictionary) -> int:
	return _main.world.trees_near(t.place.x, t.place.z, 5.0).size()


func _picture(t: Dictionary, called: String) -> void:
	var camera: Camera3D = _main.camera
	var small: bool = t.what in MUSHROOMS
	var far: float = 0.35 + 1.2 * t.size if small else 1.2 + 0.9 * t.size
	var best := Vector3.INF
	for side in 8:
		var at: Vector3 = t.place + Vector3.FORWARD.rotated(Vector3.UP, side * PI * 0.25) * far
		var eye := 0.25 if small else 1.5
		at.y = maxf(_main.world.height(at.x, at.z) + eye, t.place.y + 0.4 * eye)
		if _main.world.trees_near(at.x, at.z, 1.2).is_empty() and (best == Vector3.INF or at.y > best.y):
			best = at
	if best == Vector3.INF:
		best = t.place + Vector3(far, 1.6, 0)
	camera.global_position = best
	camera.look_at(t.place + Vector3(0, 0.3 * t.height, 0))
	await _main.picture("%s/%s.png" % [_folder, called])


func _say(good: bool, what: String) -> void:
	print("ok    " if good else "FAIL  ", what)
	_failures += int(not good)
