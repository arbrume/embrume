## Sounds made from filtered noise: surf, wind, rain, steps and blows.
class_name Sounds
extends Node

const RATE := 22050

var _loops := {}
var _bank := {}
var _voices: Array[AudioStreamPlayer] = []


func _ready() -> void:
	_loops["wind"] = _loop(_noise(6.0, 0.03, 0.35))
	_loops["surf"] = _loop(_noise(9.0, 0.09, 0.9))
	_loops["rain"] = _loop(_noise(3.0, 0.75, 0.05))
	_bank["sand"] = _hit(0.16, 0.25, 26.0, 0.0)
	_bank["litter"] = _hit(0.18, 0.6, 22.0, 0.0)
	_bank["splash"] = _hit(0.4, 0.35, 9.0, 0.0)
	_bank["chop"] = _hit(0.3, 0.35, 20.0, 190.0)
	_bank["crash"] = _hit(2.2, 0.12, 2.2, 45.0)
	for k in 6:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)


## Low-passed noise that swells `swell` of its level, closed into a loop.
func _noise(seconds: float, sharp: float, swell: float) -> PackedFloat32Array:
	var count := int(seconds * RATE)
	var tail := RATE / 2
	var raw := PackedFloat32Array()
	raw.resize(count + tail)
	var random := RandomNumberGenerator.new()
	random.seed = count
	var a := 0.0
	var b := 0.0
	for k in raw.size():
		a += (random.randf_range(-1, 1) - a) * sharp
		b += (a - b) * sharp
		var phase := TAU * k / count
		raw[k] = b * (1.0 - swell * (0.5 + 0.5 * sin(phase * 2.0) * cos(phase)))
	for k in tail:
		var t := float(k) / tail
		raw[k] = raw[k] * sqrt(t) + raw[count + k] * sqrt(1.0 - t)
	raw.resize(count)
	return _normal(raw)


func _normal(raw: PackedFloat32Array) -> PackedFloat32Array:
	var peak := 0.0001
	for v in raw:
		peak = maxf(peak, absf(v))
	for k in raw.size():
		raw[k] = raw[k] / peak * 0.8
	return raw


func _wave(raw: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(raw.size() * 2)
	for k in raw.size():
		bytes.encode_s16(k * 2, int(raw[k] * 32000.0))
	var out := AudioStreamWAV.new()
	out.format = AudioStreamWAV.FORMAT_16_BITS
	out.mix_rate = RATE
	out.data = bytes
	return out


func _loop(raw: PackedFloat32Array) -> AudioStreamPlayer:
	var wave := _wave(raw)
	wave.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wave.loop_end = raw.size()
	var voice := AudioStreamPlayer.new()
	voice.stream = wave
	voice.volume_db = -80.0
	add_child(voice)
	voice.play()
	return voice


## A burst of noise that dies away, with a tone for wood.
func _hit(seconds: float, sharp: float, decay: float, tone: float) -> AudioStreamWAV:
	var raw := PackedFloat32Array()
	raw.resize(int(seconds * RATE))
	var a := 0.0
	for k in raw.size():
		var t := float(k) / RATE
		a += (randf_range(-1, 1) - a) * sharp
		var body := sin(TAU * tone * t) * exp(-t * decay * 1.4) if tone > 0.0 else 0.0
		raw[k] = a * exp(-t * decay) * minf(t * 400.0, 1.0) + body * 0.5
	return _wave(_normal(raw))


func _play(name_of: String, volume: float) -> void:
	for voice in _voices:
		if not voice.playing:
			voice.stream = _bank[name_of]
			voice.volume_db = volume
			voice.pitch_scale = randf_range(0.88, 1.13)
			voice.play()
			return


func step(ground: Vector4, wet: bool) -> void:
	_play("splash" if wet else "litter" if ground.z < 0.6 else "sand", -17.0)


func chop() -> void:
	_play("chop", -6.0)


func pick() -> void:
	_play("litter", -12.0)


func crash(volume: float) -> void:
	_play("crash", volume)


func ambience(wind: float, surf: float, rain: float, muffled: bool) -> void:
	var low := -14.0 if muffled else 0.0
	_loops["wind"].volume_db = linear_to_db(clampf(wind / 24.0, 0.01, 1.0)) - 8.0 + low
	_loops["wind"].pitch_scale = clampf(0.75 + wind / 30.0, 0.7, 1.6)
	_loops["surf"].volume_db = linear_to_db(clampf(surf, 0.0001, 1.0)) - 6.0 + low
	_loops["rain"].volume_db = linear_to_db(clampf(rain / 8.0, 0.0001, 1.0)) - 9.0 + low
