## Sounds of steps, blows, water, wind and birds, from the sheets that `tools/sounds.py` makes.
class_name Sounds
extends Node

const LOOPS: Array[String] = ["wind", "leaves", "surf", "rain", "stream", "crickets", "cicadas"]
## Songs by climate: the coolest and the warmest place each is heard in, in degrees.
const SONGS := {
	song_blackbird = [6.0, 18.0], song_chiffchaff = [5.0, 17.0], song_robin = [5.0, 19.0],
	song_willow_warbler = [-1.0, 14.0], song_wood_warbler = [7.0, 15.0], song_woodpecker = [1.0, 18.0],
}

## Level of every loop, in decibels, that it moves towards.
var aims := {}
## Takes of every sheet.
var takes := {}
## Birds and crickets fall silent before a storm.
var hushed := false

var _loops := {}
var _left := {}
var _voices: Array[AudioStreamPlayer] = []
var _birds: Array[AudioStreamPlayer3D] = []
var _next_bird := 6.0
var _foot := 1.0


func _ready() -> void:
	# In a fight all voices together go over full scale, which would crackle.
	if not range(AudioServer.get_bus_effect_count(0)).any(func(k: int) -> bool: return AudioServer.get_bus_effect(0, k) is AudioEffectHardLimiter):
		var limiter := AudioEffectHardLimiter.new()
		limiter.ceiling_db = -1.0
		AudioServer.add_bus_effect(0, limiter)
	# What sounds in a place goes through its echo (`Cave`).
	if AudioServer.get_bus_index(Cave.BUS) < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, Cave.BUS)
	var slots: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://sounds/sheets.json"))
	for sheet: String in slots:
		takes[sheet] = _cut(load("res://sounds/%s.ogg" % sheet), slots[sheet])
	for called in LOOPS:
		var stream: AudioStreamOggVorbis = load("res://sounds/%s.ogg" % called)
		stream.loop = true
		var voice := AudioStreamPlayer.new()
		voice.stream = stream
		voice.volume_db = -80.0
		add_child(voice)
		voice.play(randf() * stream.get_length())
		_loops[called] = voice
		aims[called] = -80.0
	for k in 8:
		var voice := AudioStreamPlayer.new()
		voice.bus = Cave.BUS
		add_child(voice)
		_voices.append(voice)
	for k in 3:
		var bird := AudioStreamPlayer3D.new()
		bird.unit_size = 14.0
		bird.max_distance = 160.0
		bird.attenuation_filter_cutoff_hz = 7000.0
		add_child(bird)
		_birds.append(bird)


## The takes of a sheet, `slot` seconds apart, without the silence after each.
func _cut(sheet: AudioStreamOggVorbis, slot: float) -> Array[AudioStreamWAV]:
	var rate := AudioServer.get_mix_rate()
	var playback := sheet.instantiate_playback()
	playback.start()
	var frames := playback.mix_audio(1.0, int(sheet.get_length() * rate))
	var size := int(slot * rate)
	var out: Array[AudioStreamWAV] = []
	for k in roundi(sheet.get_length() / slot):
		var part := frames.slice(k * size, (k + 1) * size)
		var end := part.size()
		while end > 1 and absf(part[end - 1].x) < 0.0008:
			end -= 1
		var bytes := PackedByteArray()
		bytes.resize(end * 2)
		for n in end:
			bytes.encode_s16(n * 2, int(clampf(part[n].x, -1.0, 1.0) * 32767.0))
		var wave := AudioStreamWAV.new()
		wave.format = AudioStreamWAV.FORMAT_16_BITS
		wave.mix_rate = int(rate)
		wave.data = bytes
		out.append(wave)
	return out


## A take of a sheet: all of them come once, in a new order, before any comes back.
func _draw(sheet: String) -> AudioStreamWAV:
	var left: Array = _left.get(sheet, [])
	if left.is_empty():
		left = range(takes[sheet].size())
		left.shuffle()
	var k: int = left.pop_back()
	if left.is_empty():
		left = range(takes[sheet].size())
		left.shuffle()
		# The one just heard does not open the next round.
		if left.back() == k and left.size() > 1:
			left.push_front(left.pop_back())
	_left[sheet] = left
	return takes[sheet][k]


func _play(sheet: String, volume: float, spread := 0.06) -> void:
	for voice in _voices:
		if not voice.playing:
			voice.stream = _draw(sheet)
			voice.volume_db = volume
			voice.pitch_scale = randf_range(1.0 - spread, 1.0 + spread)
			voice.play()
			return


## A foot that comes down on `ground` (`Landscape.footing`) at `pace` meters per second.
func step(ground: String, pace: float) -> void:
	_foot = -_foot
	var hurry := smoothstep(1.5, 5.5, pace)
	_play("step_" + ground, lerpf(-13.0, -8.0, hurry) + randf_range(-2.5, 1.0) + 0.6 * _foot, 0.05)
	if (ground == "litter" or ground == "needles") and randf() < 0.05:
		_play("twig", randf_range(-24.0, -15.0), 0.2)


func chop() -> void:
	_play("chop", -4.0)


## A blow on a body.
func hit(volume := -4.0) -> void:
	_play("hit", volume, 0.1)


## Wood that gives way, and cloth that tears.
func crack(volume := -6.0) -> void:
	_play("crack", volume, 0.15)


func tear(volume := -5.0) -> void:
	_play("tear", volume, 0.1)


## Rock that grinds on rock.
func rumble(volume := 0.0) -> void:
	for voice in _voices:
		if not voice.playing:
			voice.stream = _draw("fall")
			voice.volume_db = volume
			voice.pitch_scale = 0.35
			voice.play()
			return


func pick() -> void:
	_play("step_grass", -12.0)


func crash(volume: float) -> void:
	_play("fall", volume)


func _process(delta: float) -> void:
	for called: String in _loops:
		var voice: AudioStreamPlayer = _loops[called]
		# Louder or fainter by steps too small to be heard as such.
		voice.volume_db = lerpf(voice.volume_db, aims[called], 1.0 - exp(-2.5 * delta))
		voice.stream_paused = voice.volume_db < -65.0


## Sets what is heard around, from 0 to 1 but for the wind (m/s), the rain (mm/h) and the air (degrees).
func ambience(here: Dictionary) -> void:
	var low := -16.0 if here.muffled else 0.0
	var db := func(share: float) -> float: return linear_to_db(clampf(share, 0.0001, 1.0)) + low
	var blow := clampf(here.wind / 18.0, 0.0, 1.0)
	aims.wind = db.call(0.03 + 0.8 * blow * (1.0 - 0.6 * here.trees)) - 11.0
	aims.leaves = db.call(pow(blow, 0.8) * here.trees * 0.7) - 13.0
	_loops.wind.pitch_scale = clampf(0.85 + here.wind / 60.0, 0.8, 1.25)
	aims.surf = db.call(here.surf) - 6.0
	aims.rain = db.call(here.rain / 8.0) - 9.0
	aims.stream = db.call(here.stream) - 10.0
	var dry: float = 0.0 if hushed else smoothstep(1.0, 0.0, here.rain) * smoothstep(11.0, 5.0, here.wind) * here.land
	aims.crickets = db.call(0.10 * dry * (1.0 - here.day) * smoothstep(11.0, 17.0, here.air))
	aims.cicadas = db.call(0.05 * dry * smoothstep(0.6, 1.0, here.day) * smoothstep(19.0, 23.0, here.air) * here.trees)


## Lets a bird sing now and then from the crowns around, more of them early and late in the day.
func birds(delta: float, eye: Vector3, here: Dictionary) -> void:
	_next_bird -= delta
	if _next_bird > 0.0:
		return
	_next_bird = randf_range(3.0, 11.0) / maxf(0.35, here.dawn)
	if here.day < 0.15 or here.trees < 0.12 or here.rain > 1.5 or here.wind > 12.0 or here.muffled or hushed:
		return
	var singers := SONGS.keys().filter(func(s: String) -> bool: return here.air > SONGS[s][0] and here.air < SONGS[s][1])
	for bird in _birds:
		if not bird.playing and not singers.is_empty():
			# The same bird stays at its post for a while.
			if not bird.has_meta("song") or randf() < 0.3 or bird.position.distance_to(eye) > 90.0 or not singers.has(bird.get_meta("song")):
				bird.set_meta("song", singers.pick_random())
				var way := randf() * TAU
				bird.position = eye + Vector3(cos(way), 0, sin(way)) * randf_range(14.0, 55.0) + Vector3.UP * randf_range(6.0, 16.0)
			bird.stream = _draw(bird.get_meta("song"))
			bird.volume_db = randf_range(-14.0, -7.0)
			bird.pitch_scale = randf_range(0.97, 1.03)
			bird.play()
			return
