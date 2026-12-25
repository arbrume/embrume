## The music: a piece for where the castaway is and what the weather does, with silence between.
##
## The pieces are read from the folder `music` of the data; without it the game plays on in silence.
class_name Music
extends Node

const BUS := "Music"
## Pieces by mood, without `.mp3`.
const PIECES := {
	waking = ["waking"], island = ["island"], beacon = ["beacon"], boss = ["boss"], storm = ["storm"],
	sail = ["sail_open", "sail_fair"], sail_dawn = ["sail_dawn"], sail_evening = ["sail_evening"], sail_night = ["sail_night"],
	sail_becalmed = ["sail_becalmed"], sail_fog = ["sail_fog"], sail_rising = ["sail_rising"], sail_heavy = ["sail_heavy"],
	sail_land = ["sail_land"],
}
## Shortest and longest silence between two pieces, in seconds: ashore, and at sea.
const REST := [90.0, 200.0]
const REST_AT_SEA := [8.0, 25.0]
## Loudness of a piece under the sounds of the place, and how much lower it goes under the voice.
const LEVEL := -11.0
const UNDER_VOICE := -6.0

## The mood of the piece that plays, empty for none.
var mood := ""
var playing := ""
## Whether the castaway speaks.
var hushed := false

var _folder := ""
var _voice := AudioStreamPlayer.new()
var _rest := 6.0
var _wanted := ""
var _held := 0.0
var _leaving := 0.0
var _last := ""
var _look := 0.0
var _far_out := false
var _landfall := 0.0


func setup(folder: String) -> void:
	_folder = folder
	process_mode = Node.PROCESS_MODE_ALWAYS
	if AudioServer.get_bus_index(BUS) < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, BUS)
	_voice.bus = BUS
	add_child(_voice)
	_voice.finished.connect(_ended)


static func loudness(share: float) -> void:
	var bus := AudioServer.get_bus_index(BUS)
	if bus >= 0:
		AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(share, 0.0001)))


## The mood for what is `here`: fight, aboard, landfall and light as yes or no, wind in m/s, rain in
## mm/h, fog and day from 0 to 1, and the hour. The limits are chosen by judgement.
static func mood_of(here: Dictionary) -> String:
	if here.get("fight", false):
		return "boss"
	if not here.aboard:
		if here.wind > 13.0 or here.rain > 6.0:
			return "storm"
		if here.light:
			return "beacon"
		return "island" if here.day > 0.15 else ""
	if here.wind > 14.0 or here.rain > 8.0:
		return "sail_heavy"
	if here.fog > 0.4:
		return "sail_fog"
	if here.wind > 10.0:
		return "sail_rising"
	if here.landfall:
		return "sail_land"
	if here.wind < 1.5:
		return "sail_becalmed"
	if here.day < 0.15:
		return "sail_night"
	if here.hour > 4.0 and here.hour < 8.0:
		return "sail_dawn"
	return "sail_evening" if here.hour > 17.0 else "sail"


## Whether a piece gives way at once: others are heard to their end.
static func breaks(from: String, to: String) -> bool:
	if from == "waking":
		return false
	return from.begins_with("sail") != to.begins_with("sail") or to in ["boss", "storm", "sail_heavy", "sail_land"] or from in ["boss", "storm", "sail_heavy"]


func begin(which: String) -> void:
	var left: Array = PIECES[which].filter(func(p: String) -> bool: return p != _last)
	var piece: String = PIECES[which][0] if left.is_empty() else left.pick_random()
	var file := "%s/%s.mp3" % [_folder, piece]
	_leaving = 0.0
	if not FileAccess.file_exists(file):
		_rest = 60.0
		return
	_voice.stream = AudioStreamMP3.load_from_file(file)
	_voice.volume_db = LEVEL
	_voice.play()
	mood = which
	playing = piece
	_last = piece


func _ended() -> void:
	var span: Array = REST_AT_SEA if mood.begins_with("sail") else REST
	_rest = randf_range(span[0], span[1])
	mood = ""
	playing = ""


func advance(delta: float, here: Dictionary) -> void:
	var want := mood_of(here)
	_held = _held + delta if want == _wanted else 0.0
	_wanted = want
	if playing == "":
		_rest -= delta
		# Going aboard or into a storm does not wait for the end of a long silence.
		if (want.begins_with("sail") or want == "storm") and _held > 6.0:
			_rest = minf(_rest, REST_AT_SEA[1])
		if want == "boss":
			begin(want)
			return
		if _rest <= 0.0 and want != "" and _held > 3.0:
			begin(want)
		return
	if _leaving > 0.0:
		_leaving -= delta
		_voice.volume_db -= delta * 9.0
		if _leaving <= 0.0:
			_voice.stop()
			_ended()
			_rest = 1.5
		return
	_voice.volume_db = move_toward(_voice.volume_db, LEVEL + (UNDER_VOICE if hushed else 0.0), delta * 8.0)
	if want != mood and _held > (0.0 if want == "boss" else 8.0) and breaks(mood, want):
		_leaving = 1.0 if want == "boss" else 5.0


## Land rises ahead of a boat that had none about it: true for the two minutes after.
func landfall(boat: Boat, world: EmbrumeWorld, delta: float) -> bool:
	_landfall -= delta
	_look -= delta
	if boat == null:
		_far_out = false
		_landfall = 0.0
	elif _look <= 0.0:
		_look = 1.5
		var at := boat.global_position
		var near := false
		for reach: float in [200.0, 400.0, 600.0]:
			for k in 12:
				near = near or world.height(at.x + cos(k * TAU / 12) * reach, at.z + sin(k * TAU / 12) * reach) > 0.5
		if not near:
			_far_out = true
		elif _far_out:
			_far_out = false
			_landfall = 120.0
	return _landfall > 0.0
