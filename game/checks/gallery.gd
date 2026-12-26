## Takes pictures of the world: `-- --script=res://checks/gallery.gd --pictures=FOLDER`,
## with `--views=NAME,NAME` for some of [constant VIEWS] only and
## `--quality=0.4` for another reach of the forests.
extends Node

## Kind of place, height of the eye, pitch, hour of the day, and the weather to wait for.
## `clearing` and `woods` take the code of a biome (`Biome` in `climate.rs`).
const VIEWS := {
	"tundra": ["clearing 2", 1.7, 0, 10.0, "fair"],
	"boreal_forest": ["clearing 3", 1.7, 1, 9.0, "fair"],
	"temperate_rainforest": ["woods 4", 1.7, 4, 11.0, "fair"],
	"temperate_forest": ["woods 5", 1.7, 4, 10.5, "fair"],
	"meadow": ["clearing 3", 1.1, -14, 10.5, "fair"],
	"mediterranean": ["clearing 6", 1.7, 1, 16.5, "fair"],
	"steppe": ["clearing 7", 1.7, 0, 9.5, "fair"],
	"savanna": ["clearing 8", 1.7, 0, 17.0, "fair"],
	"dry_forest": ["woods 9", 1.7, 4, 10.0, "fair"],
	"rainforest": ["woods 10", 1.7, 6, 11.0, "fair"],
	"wetland": ["clearing 11", 1.7, -2, 9.0, "fair"],
	"stream": ["stream", 2.2, -10, 11.0, "fair"],
	"beach": ["beach", 1.7, 1, 9.0, "fair"],
	"summit": ["summit", 40.0, -10, 17.0, "fair"],
	"islands": ["sea", 450.0, -14, 9.5, "fair"],
	"open_sea": ["sea", 3.0, 2, 11.0, "fair"],
	"sunset": ["sea", 4.0, 4, 18.7, "fair"],
	"storm": ["sea", 4.0, 2, 13.0, "gale"],
	"rain": ["woods 5", 1.7, 4, 14.0, "rain"],
	"fog": ["beach", 1.7, 1, 7.5, "fog"],
	"dusk": ["sea", 4.0, 4, 19.6, "fair"],
	"night": ["beach", 1.7, 14, 23.5, "fair"],
	"under_water": ["shallows", -1.2, -8, 12.0, "fair"],
}

var _main: Node
var _world: EmbrumeWorld
var _folder := "."
var _random := RandomNumberGenerator.new()


func run(main: Node) -> void:
	_main = main
	_world = main.world
	var wanted: PackedStringArray = VIEWS.keys()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--pictures="):
			_folder = argument.trim_prefix("--pictures=")
		elif argument.begins_with("--views="):
			wanted = argument.trim_prefix("--views=").split(",")
		elif argument.begins_with("--quality="):
			main.landscape.forest.quality = float(argument.trim_prefix("--quality="))
	main.playing = false
	main.hud.visible = false
	main.sky.speed = 0.0
	main.player.visible = false
	main.player.put_away()
	for called in wanted:
		var v: Array = VIEWS[called]
		var at := _place(v[0])
		if at == Vector3.INF:
			print("no place for ", called)
			continue
		var ground := _world.height(at.x, at.y)
		main.camera.global_position = Vector3(at.x, maxf(ground, 0.0) + v[1] if v[1] > 0.0 else maxf(ground + 0.5, float(v[1])), at.y)
		main.camera.rotation_degrees = Vector3(v[2], -at.z, 0)
		main.sky.hours = _wait_for(v[4], at.x, at.y, v[3])
		if called in ["sunset", "dusk"]:
			main.camera.rotation_degrees.y = 75.0
		await main.picture("%s/%s.png" % [_folder, called])
	get_tree().quit()


## Place of a kind: x, z and the yaw to look to (0 north, 90 east).
func _place(kind: String) -> Vector3:
	_random.seed = 11
	var parts := kind.split(" ")
	match parts[0]:
		"beach":
			var b: Vector3 = _main.crafting.home
			return Vector3(b.x, b.z, _open_view(b.x, b.z).x)
		"stream":
			return _stream()
	var best := Vector3.INF
	var score := -INF
	for k in 60000:
		var x := _random.randf_range(-12900, 12900)
		var z := _random.randf_range(-7300, 7300)
		var worth := _worth(parts, x, z)
		if worth > score:
			var view := _land_view(x, z) if parts[0] == "clearing" else _open_view(x, z)
			if parts[0] == "clearing":
				worth += view.y
			if worth > score:
				score = worth
				best = Vector3(x, z, view.x)
	return best


func _worth(parts: PackedStringArray, x: float, z: float) -> float:
	var y := _world.height(x, z)
	match parts[0]:
		"summit":
			return y
		"shallows":
			return -absf(y + 4.5) - absf(absf(_world.latitude(z).x) - 45.0) * 0.1 if y < 0.0 else -INF
		"sea":
			# Deep water in the middle latitudes, islands all around.
			if y > -25.0 or absf(z) > 4000.0:
				return -INF
			var land := 0
			for a in 16:
				land += int(_world.height(x + cos(a * TAU / 16) * 1300.0, z + sin(a * TAU / 16) * 1300.0) > 0.0)
			return -absf(land - 8.0)
	if _world.biome(x, z) != int(parts[1]) or _world.normal(x, z).y < 0.93 or y < 4.0:
		return -INF
	var light := _world.ground(x, z).z
	var worth := minf(light, 0.8) * 4.0 if parts[0] == "clearing" else -light * 4.0
	for a in 8:
		worth += 0.3 * float(_world.biome(x + cos(a * TAU / 8) * 60.0, z + sin(a * TAU / 8) * 60.0) == int(parts[1]))
	# Room for the eye between the branches.
	for t in _world.trees_near(x, z, 14.0 if parts[0] == "clearing" else 3.5):
		worth -= 0.3 if parts[0] == "clearing" else 0.8
	return worth


## Yaw of the direction where the land falls the most over 250 m, and the fall.
func _open_view(x: float, z: float) -> Vector2:
	var best := Vector2(0, -INF)
	for a in 12:
		var down := _world.height(x, z) - maxf(_world.height(x + sin(a * TAU / 12) * 250.0, z - cos(a * TAU / 12) * 250.0), -5.0)
		if down > best.y:
			best = Vector2(a * 30.0, down)
	return best


## Yaw of the direction with the most land in sight, and how good the view is.
func _land_view(x: float, z: float) -> Vector2:
	var best := Vector2(0, -INF)
	var eye := _world.height(x, z)
	for a in 12:
		var worth := 0.0
		for far: float in [60.0, 150.0, 400.0, 900.0]:
			var y := _world.height(x + sin(a * TAU / 12) * far, z - cos(a * TAU / 12) * far)
			worth += 0.4 * float(y > 1.0) - (1.0 if far < 200.0 and y > eye + 0.12 * far else 0.0)
		if worth > best.y:
			best = Vector2(a * 30.0, worth)
	return best


## The middle of the widest stream, looking down it.
func _stream() -> Vector3:
	var best := Vector3.INF
	var wide := 0.0
	for line in _world.streams():
		var p: Vector4 = line[line.size() / 2]
		var q: Vector4 = line[line.size() / 2 - 1]
		if p.w > wide and p.y > 4.0:
			wide = p.w
			best = Vector3(q.x, q.z, rad_to_deg(atan2(p.x - q.x, q.z - p.z)))
	return best


## The day in the next hundred when the weather at that hour is the most like `kind`.
func _wait_for(kind: String, x: float, z: float, hour: float) -> float:
	var best := hour
	var score := -INF
	for day in 100:
		var w: Dictionary = _main.sky.weather.at(x, z, day * 24.0 + hour)
		var worth: float = {
			fair = -absf(w.cover - 0.4) - 5.0 * w.rain - 3.0 * w.fog,
			gale = minf(w.wind.length(), 22.0) + 3.0 * minf(w.rain, 3.0), rain = w.rain, fog = w.fog - 2.0 * w.rain,
		}[kind]
		if worth > score:
			score = worth
			best = day * 24.0 + hour
	return best
