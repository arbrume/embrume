## Takes pictures of the world: `-- --script=res://checks/gallery.gd --pictures=FOLDER`,
## with `--views=NAME,NAME` for some of [constant VIEWS] only.
extends Node

## Place (x, z), height of the eye, yaw (0 north, 90 east), pitch, hour of the day, and the
## weather to wait for.
const VIEWS := {
	"temperate_forest": [-672, -2912, 1.7, 30, 4, 10.5, "fair"],
	"tropical_forest": [1408, 5408, 1.7, 120, 6, 10.0, "fair"],
	"mediterranean": [-512, 3008, 1.7, 40, 2, 16.5, "fair"],
	"boreal": [1248, -6752, 1.7, 200, 2, 9.0, "fair"],
	"mountain": [128, 1568, 60, 330, -8, 17.5, "fair"],
	"open_sea": [-3500, -2400, 3.0, 90, 2, 11.0, "fair"],
	"sunset": [-3500, -2400, 4.0, 285, 4, 19.4, "fair"],
	"storm": [-3500, -2400, 4.0, 90, 2, 13.0, "gale"],
	"rain": [-672, -2912, 1.7, 30, 4, 14.0, "rain"],
	"fog": [3194, -2553, 1.7, 180, 1, 7.5, "fog"],
	"night": [3194, -2553, 1.7, 150, 14, 23.5, "fair"],
	"seagrass_bed": [3230, -2480, -1.0, 150, -6, 12.0, "fair"],
	"islands": [-3500, -2400, 500, 100, -14, 9.5, "fair"],
}

## Views of a clearing of a biome, by its code (`Biome` in `climate.rs`), with an open view.
const BIOMES := {
	"tundra": 2, "boreal_forest": 3, "temperate_rainforest": 4, "mediterranean_woods": 6, "steppe": 7,
	"savanna": 8, "tropical_dry_forest": 9, "rainforest": 10, "wetland": 11, "snow": 13,
}

var _main: Node
var _folder := "."


func run(main: Node) -> void:
	_main = main
	var wanted: PackedStringArray = VIEWS.keys() + BIOMES.keys() + ["stream"]
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--pictures="):
			_folder = argument.trim_prefix("--pictures=")
		elif argument.begins_with("--views="):
			wanted = argument.trim_prefix("--views=").split(",")
	main.playing = false
	main.hud.visible = false
	main.sky.speed = 0.0
	main.player._hand.visible = false
	for called in wanted:
		var v: Array = VIEWS[called] if VIEWS.has(called) else _stream() if called == "stream" else _clearing(BIOMES[called])
		if v.is_empty():
			print("no place for ", called)
			continue
		var ground: float = main.world.height(v[0], v[1])
		main.camera.global_position = Vector3(v[0], maxf(ground, 0.0) + v[2] if v[2] > 0.0 else maxf(ground + 0.5, float(v[2])), v[1])
		main.camera.rotation_degrees = Vector3(v[4], -float(v[3]), 0)
		main.sky.hours = _wait_for(v[6], v[0], v[1], v[5])
		await main.picture("%s/%s.png" % [_folder, called])
	get_tree().quit()


## A gentle clearing whose surroundings are of one biome, looking where the land falls most.
func _clearing(code: int) -> Array:
	var random := RandomNumberGenerator.new()
	random.seed = 11
	var world: RiveWorld = _main.world
	var best := []
	var score := -INF
	for k in 60000:
		var x := random.randf_range(-8000, 8000)
		var z := random.randf_range(-8000, 8000)
		if world.biome(x, z) != code or world.normal(x, z).y < 0.93:
			continue
		var worth := minf(world.ground(x, z).z, 0.8) * 4.0
		var fall := -INF
		var yaw := 0.0
		for a in 12:
			var d := Vector2(sin(a * TAU / 12), -cos(a * TAU / 12))
			worth += 0.3 * float(world.biome(x + d.x * 60.0, z + d.y * 60.0) == code)
			var down := world.height(x, z) - maxf(world.height(x + d.x * 250.0, z + d.y * 250.0), -5.0)
			if down > fall:
				fall = down
				yaw = a * 30.0
		worth += clampf(fall / 20.0, -1.0, 1.5)
		if worth > score:
			score = worth
			best = [x, z, 1.8, yaw, -2, 10.0, "fair"]
	return best


## The middle of the widest stream, from its bank.
func _stream() -> Array:
	var best := []
	var wide := 0.0
	for line in _main.world.streams():
		var p: Vector4 = line[line.size() / 2]
		var q: Vector4 = line[line.size() / 2 - 1]
		if p.w > wide and p.y > 4.0:
			wide = p.w
			best = [q.x, q.z, 2.2, rad_to_deg(atan2(p.x - q.x, q.z - p.z)), -14, 10.0, "fair"]
	return best


## The day in the next hundred when the weather at that hour is the most like `kind`.
func _wait_for(kind: String, x: float, z: float, hour: float) -> float:
	var best := hour
	var score := -INF
	for day in 100:
		var w: Dictionary = _main.sky.weather.at(x, z, day * 24.0 + hour)
		var worth: float = {
			fair = -absf(w.cover - 0.4) - 5.0 * w.rain - 3.0 * w.fog,
			gale = minf(w.wind.length(), 22.0) + 3.0 * minf(w.rain, 3.0), rain = w.rain, fog = w.fog,
		}[kind]
		if worth > score:
			score = worth
			best = day * 24.0 + hour
	return best
