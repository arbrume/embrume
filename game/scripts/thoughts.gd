## What the castaway says to nobody, each thing once in a game: a voice, and its words below.
##
## The voices are read from `voices/man` and `voices/woman` of the data; without them the words stay.
class_name Thoughts
extends Node

const LINES := {
	sand = "Sand… Why is there sand?",
	how = "How did I get here? I don't remember a boat. I don't remember… anything.",
	hello = "Hello? Anyone? … No. Of course not.",
	plan = "Okay. Water, food, fire. Then answers.",
	light = "What is that? A light… going straight up. Somebody put that there.",
	hill = "It's gone. So it only shows at night. That hill, then.",
	cave = "The light came from in here… And something is breathing.",
	weather = "The sky is turning. I do not want to be out on the water for this.",
	leaving = "Nobody knows what's out there. Me least of all. Let's go.",
}
## What is said on waking, before anything else.
const WAKING: Array[String] = ["sand", "how", "hello", "plan"]

## The things already said, and those still to say, which a saved game keeps too.
var said: Array[String] = []
var waiting: Array[String] = []

var _game: Node
var _voice := AudioStreamPlayer.new()
var _left := 0.0
var _pause := 0.0
var _since := {}


func setup(game: Node) -> void:
	_game = game
	add_child(_voice)


func speaking() -> bool:
	return _left > 0.0


## Whether something was said, or is about to be.
func knows(key: String) -> bool:
	return key in said or key in waiting


## Says something soon, unless it was said before.
func say(key: String) -> void:
	if not knows(key):
		waiting.append(key)


func advance(delta: float) -> void:
	if _left > 0.0:
		_left -= delta
		if _left <= 0.0:
			_pause = 2.2
			_game.hud.speak("")
		return
	_pause -= delta
	if _pause <= 0.0 and not waiting.is_empty():
		_speak(waiting.pop_front())


func _speak(key: String) -> void:
	said.append(key)
	var file := "%s/voices/%s/%s.mp3" % [_game.data, _game.player.body.who, key]
	_left = 1.5 + LINES[key].length() / 14.0
	if FileAccess.file_exists(file):
		_voice.stream = AudioStreamMP3.load_from_file(file)
		_voice.play()
		_left = _voice.stream.get_length() + 0.4
	_game.hud.speak(LINES[key])


## True once something has been so for some seconds without a break.
func _lasting(key: String, so: bool, seconds: float, delta: float) -> bool:
	_since[key] = _since.get(key, 0.0) + delta if so else 0.0
	return _since[key] >= seconds


## Looks for reasons to speak.
func notice(delta: float) -> void:
	var player: Player = _game.player
	var sky: Sky3D = _game.sky
	var beacon: Beacon = _game.beacon
	if not knows("light") and _lasting("light", beacon_in_view(), 1.0, delta):
		say("light")
	if knows("light") and not knows("hill") and _lasting("hill", beacon.shine <= 0.0 and sky.day_light() > 0.4 and beacon.in_sight(_game.camera.global_position), 3.0, delta):
		say("hill")
	if not knows("cave") and _lasting("cave", _game.landscape.cave.holds(player.position) and _game.landscape.cave.daylight(player.position) < 0.08, 1.5, delta):
		say("cave")
	var bad: bool = sky.wind.length() > 11.0 or sky.here.rain > 6.0
	if not knows("weather") and _lasting("weather", bad and player.boat == null and player.position.y < 12.0, 5.0, delta):
		say("weather")
	if not knows("leaving") and _lasting("leaving", player.boat != null and player.boat.speed_knots() > 1.0, 8.0, delta):
		say("leaving")


## Whether the light stands in the picture, with neither ground nor close trees before it.
func beacon_in_view() -> bool:
	var beacon: Beacon = _game.beacon
	var camera: Camera3D = _game.camera
	if beacon.shine < 0.6 or _game.sky.here.fog > 0.5:
		return false
	var eye := camera.global_position
	var to := beacon.position - eye
	var way := Vector2(to.x, to.z).normalized()
	var ahead := -camera.global_basis.z
	if way.dot(Vector2(ahead.x, ahead.z).normalized()) < 0.85 or not beacon.in_sight(eye):
		return false
	# The light shows above the crowns that do not reach the top of the picture.
	var top := minf(asin(ahead.y) + deg_to_rad(camera.fov * 0.4), atan((Beacon.HEIGHT * 0.5 - Horizon.sinking_at(beacon.position)) / maxf(Vector2(to.x, to.z).length(), 1.0)))
	for tree: Vector4 in _game.world.trees_near(eye.x, eye.z, 40.0):
		var off := Vector2(tree.x - eye.x, tree.y - eye.z)
		var crown: float = _game.world.height(tree.x, tree.y) + tree.z - eye.y
		if off.dot(way) > 0.0 and absf(off.cross(way)) < tree.z * 0.15 and crown > off.dot(way) * tan(top):
			return false
	return true
