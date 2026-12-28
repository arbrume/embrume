## The hour, the sun, the clouds, the fog and the wind.
class_name Sky3D
extends Node3D

## Seconds of play per hour of the game.
const HOUR := 60.0

var weather := EmbrumeWeather.new()
## Hours since the start of the game, which starts on a morning.
var hours := 8.0
var speed := 1.0
## The weather where the camera is.
var here := {}
var wind := Vector2.ZERO
var environment := Environment.new()
var sun := DirectionalLight3D.new()
var under_water := false
## How much a cave keeps the air of the open from the eye, from 0 to 1.
var enclosed := 0.0
## Values that take the place of those of the weather, for checks and the test mode; the drawn clouds do not follow them.
var forced := {}
## The hour from which they do; the weather turns to them in the hour before.
var forced_from := -INF

var _material := ShaderMaterial.new()
var _clouds := Clouds.new()
var _map: ImageTexture
var _map_age := INF
var _way := Vector4.ZERO
var _drift := Vector2.ZERO
var _wetness := 0.0
var _latitude := 45.0


func setup(world_seed: int) -> void:
	weather.set_seed(world_seed)
	_material.shader = load("res://shaders/sky.gdshader")
	add_child(_clouds)
	_clouds.setup(_material)
	var sky := Sky.new()
	sky.sky_material = _material
	sky.process_mode = Sky.PROCESS_MODE_REALTIME
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.adjustment_enabled = true
	environment.adjustment_contrast = 1.16
	environment.adjustment_saturation = 0.98
	environment.ssao_enabled = true
	environment.ssao_radius = 1.6
	environment.ssao_intensity = 1.6
	environment.glow_enabled = true
	environment.glow_intensity = 0.25
	environment.glow_bloom = 0.02
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	environment.fog_aerial_perspective = 0.85
	environment.fog_sky_affect = 0.0
	var holder := WorldEnvironment.new()
	holder.environment = environment
	add_child(holder)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 170.0
	sun.directional_shadow_split_1 = 0.06
	sun.directional_shadow_split_2 = 0.18
	sun.directional_shadow_split_3 = 0.45
	sun.directional_shadow_blend_splits = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.light_angular_distance = 0.5
	add_child(sun)


## Direction to the sun: latitude of the place, positive in the north, on a day of late spring in both
## halves of the world. About the equator the one season turns into the other.
func sun_direction(latitude: float, at: float) -> Vector3:
	var hour_angle := (at / 24.0 - 0.5) * TAU
	var tilt := deg_to_rad(17.0 * clampf(latitude / 20.0, -1.0, 1.0))
	var lat := deg_to_rad(latitude)
	var up := sin(lat) * sin(tilt) + cos(lat) * cos(tilt) * cos(hour_angle)
	var east := -cos(tilt) * sin(hour_angle)
	var north := cos(lat) * sin(tilt) - sin(lat) * cos(tilt) * cos(hour_angle)
	return Vector3(east, up, -north).normalized()


## The weather at a place and an hour.
func weather_at(x: float, z: float, at: float) -> Dictionary:
	var out := weather.at(x, z, at)
	var share := clampf(at - forced_from + 1.0, 0.0, 1.0)
	if share >= 1.0:
		out.merge(forced, true)
	elif share > 0.0:
		for key: String in forced:
			out[key] = lerp(out[key], forced[key], share)
	if share > 0.0 and forced.has("wind"):
		out.bearing = fposmod(rad_to_deg(atan2(-out.wind.x, out.wind.y)), 360.0)
	return out


func advance(delta: float, eye: Vector3, world: EmbrumeWorld, time: float) -> void:
	hours += delta * speed / HOUR
	here = weather_at(eye.x, eye.z, hours)
	wind = here.wind
	_latitude = world.latitude(eye.z).x
	_drift += wind * 1.6 * delta * maxf(speed, 1.0)
	_map_age += delta * maxf(speed, 1.0)
	if _map_age > 1.0:
		_map_age = 0.0
		var image := weather.map(hours)
		_clouds.weather = image
		if _map == null:
			_map = ImageTexture.create_from_image(image)
			RenderingServer.global_shader_parameter_set("weather_map", _map)
		else:
			_map.update(image)
	var target := clampf(here.rain * 1.2, 0.0, 1.0)
	_wetness = move_toward(_wetness, target, delta * maxf(speed, 1.0) * (0.03 if target > _wetness else 0.006))
	_light(eye)
	_air(eye)
	var strength := maxf(wind.length(), 0.01)
	RenderingServer.global_shader_parameter_set("wind", Vector4(wind.x / strength, wind.y / strength, strength, 0))
	_way += Vector4(wind.x, wind.y, wind.x / strength, wind.y / strength) * delta
	RenderingServer.global_shader_parameter_set("wind_drift", _way)
	RenderingServer.global_shader_parameter_set("clock", time)
	RenderingServer.global_shader_parameter_set("frame", float(Engine.get_process_frames() % 64))
	RenderingServer.global_shader_parameter_set("cloud_drift", _drift)
	RenderingServer.global_shader_parameter_set("wetness", _wetness)
	_clouds.advance(eye, _drift, time)


func settle(eye: Vector3) -> void:
	here = weather_at(eye.x, eye.z, hours)
	_wetness = clampf(here.rain * 1.2, 0.0, 1.0)
	_map_age = INF
	_clouds.redraw()


func day_light() -> float:
	return smoothstep(-0.1, 0.2, sun_direction(_latitude, hours).y)


func _light(eye: Vector3) -> void:
	var toward := sun_direction(_latitude, hours)
	# The moon stands opposite the sun, a little higher.
	var moon := Vector3(-toward.x, -toward.y + 0.25, -toward.z).normalized()
	_material.set_shader_parameter("eye", eye)
	_material.set_shader_parameter("moon_direction", moon)
	_clouds.light = toward
	_clouds.moon = moon
	RenderingServer.global_shader_parameter_set("sun", Vector4(toward.x, toward.y, toward.z, 1.0))
	var is_day := toward.y > -0.07
	var source := toward if is_day else moon
	source.y = maxf(source.y, 0.02)
	sun.look_at_from_position(source.normalized() * 10.0, Vector3.ZERO, Vector3.UP if absf(source.y) < 0.99 else Vector3.RIGHT)
	if is_day:
		# Transmittance of the air along the slant way (Kasten and Young 1989).
		var angle := rad_to_deg(asin(clampf(toward.y, 0.0, 1.0)))
		var mass := 1.0 / (maxf(toward.y, 0.0) + 0.50572 * pow(angle + 6.07995, -1.6364))
		var color := Vector3(exp(-0.075 * mass), exp(-0.145 * mass), exp(-0.305 * mass))
		var peak := maxf(color.x, 0.0001)
		sun.light_color = Color(1.0, color.y / peak, color.z / peak).linear_to_srgb()
		sun.light_energy = 6.0 * peak * smoothstep(-0.07, 0.03, toward.y)
	else:
		sun.light_color = Color(0.72, 0.82, 1.0)
		sun.light_energy = 0.11 * smoothstep(0.0, 0.15, moon.y)


func _air(eye: Vector3) -> void:
	var haze: float = 1.0 + 2.0 * here.cover + 9.0 * here.fog + 0.35 * here.rain
	var gloom: float = smoothstep(0.55, 0.95, here.cover) * lerpf(0.5, 1.0, here.layer)
	_material.set_shader_parameter("haze", minf(haze, 14.0))
	_clouds.haze = minf(haze, 14.0)
	_material.set_shader_parameter("gloom", gloom)
	if under_water:
		environment.fog_density = 0.055
		environment.fog_aerial_perspective = 0.0
		environment.fog_light_color = Color(0.08, 0.40, 0.46)
		environment.fog_light_energy = 0.8 * day_light() + 0.01
		_veil(1.0)
		return
	var lit := day_light()
	var misty := smoothstep(0.15, 0.7, here.fog)
	environment.fog_aerial_perspective = 0.85 * (1.0 - misty)
	environment.fog_density = 0.000014 * haze + 0.0045 * pow(here.fog, 2.0) + 0.022 * pow(here.fog, 5.0) + 0.00018 * here.rain
	environment.fog_density *= 1.0 - enclosed
	environment.fog_light_color = Color(0.62, 0.72, 0.84).lerp(Color(0.70, 0.74, 0.78), gloom)
	environment.fog_light_energy = 0.9 * lit * (1.0 - 0.6 * gloom) + 0.012
	environment.fog_sun_scatter = 0.12
	_veil(misty)


## Hides a share of the sky behind the fog, or behind the water.
func _veil(share: float) -> void:
	var c := environment.fog_light_color.srgb_to_linear() * environment.fog_light_energy
	_material.set_shader_parameter("fog", Vector4(c.r, c.g, c.b, share))
