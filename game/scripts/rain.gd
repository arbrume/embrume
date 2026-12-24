## Rain or snow around the camera.
class_name Rain
extends GPUParticles3D

var _process_material := ParticleProcessMaterial.new()
var _drop := StandardMaterial3D.new()
var _quad := QuadMesh.new()


func _ready() -> void:
	amount = 9000
	lifetime = 1.1
	preprocess = 1.0
	local_coords = false
	visibility_aabb = AABB(Vector3(-40, -40, -40), Vector3(80, 80, 80))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_process_material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_process_material.emission_box_extents = Vector3(17, 1, 17)
	_process_material.gravity = Vector3.ZERO
	_process_material.spread = 1.5
	process_material = _process_material
	# Each drop lies along its way, so that the wind slants the rain.
	transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	_drop.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	_drop.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_drop.albedo_color = Color(0.75, 0.80, 0.86, 0.20)
	# A drop just before the eye would cross the whole picture.
	_drop.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	_drop.distance_fade_min_distance = 1.0
	_drop.distance_fade_max_distance = 4.0
	_quad.material = _drop
	draw_pass_1 = _quad
	emitting = false


func follow(eye: Vector3, sky: Sky3D, covered: bool) -> void:
	var rain: float = sky.here.rain
	emitting = rain > 0.08 and not covered and not sky.under_water
	amount_ratio = clampf(rain / 9.0, 0.06, 1.0)
	var snow: bool = sky.here.temperature - EmbrumeWorld.lapse() * maxf(eye.y, 0.0) < 1.0
	var fall := 1.6 if snow else 9.0
	var push := Vector3(sky.wind.x, 0, sky.wind.y) * (0.9 if snow else 0.55)
	var way := push + Vector3.DOWN * fall
	_process_material.direction = way.normalized()
	_process_material.initial_velocity_min = way.length() * 0.95
	_process_material.initial_velocity_max = way.length() * 1.05
	lifetime = 5.0 if snow else 1.5
	_quad.size = Vector2(0.02, 0.02) if snow else Vector2(0.006, 0.42)
	_drop.albedo_color.a = 0.8 if snow else 0.20
	global_position = eye + Vector3.UP * 8.0 - push * 0.6
