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

var _main: Node
var _folder := "."


func run(main: Node) -> void:
	_main = main
	var wanted: PackedStringArray = VIEWS.keys()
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
		var v: Array = VIEWS[called]
		var ground: float = main.world.height(v[0], v[1])
		main.camera.global_position = Vector3(v[0], maxf(ground, 0.0) + v[2] if v[2] > 0.0 else maxf(ground + 0.5, float(v[2])), v[1])
		main.camera.rotation_degrees = Vector3(v[4], -float(v[3]), 0)
		main.sky.hours = _wait_for(v[6], v[0], v[1], v[5])
		await main.picture("%s/%s.png" % [_folder, called])
	get_tree().quit()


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
