## The clouds, drawn on panoramas of the sky a strip per frame.
##
## Each panorama shows one moment, with noise that never changes. The sky moves the last two
## with the wind and fades from one to the other, so that no frame differs much from the next.
class_name Clouds
extends Node

const SIZE := Vector2i(4096, 1024)
const STRIPS := 32
## Meters that only waking elsewhere can cover while two panoramas are drawn.
const JUMP := 500.0

var weather: Image
var light := Vector3.UP
var moon := Vector3.UP
var haze := 1.0

var _sky: ShaderMaterial
var _pen := ShaderMaterial.new()
var _weather: ImageTexture
var _views: Array[SubViewport] = []
var _rects: Array[ColorRect] = []
## Where the eye was and how far the wind had blown when each panorama was begun.
var _eyes: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _drifts: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
## The older and the newer panorama shown, and the one being drawn.
var _before := 0
var _after := 0
var _drawn := 0
var _strip := 0
var _whole := true


func setup(sky: ShaderMaterial) -> void:
	add_to_group(Crossing.CROSSERS)
	_sky = sky
	_pen.shader = load("res://shaders/clouds.gdshader")
	var noise := ImageTexture3D.new()
	var slices := EmbrumeNoise.clouds()
	noise.create(Image.FORMAT_RG8, slices[0].get_width(), slices[0].get_height(), slices.size(), false, slices)
	_pen.set_shader_parameter("cloud_noise", noise)
	_pen.set_shader_parameter("panorama_size", Vector2(SIZE))
	for k in 3:
		var view := SubViewport.new()
		view.size = SIZE
		view.disable_3d = true
		view.use_hdr_2d = true
		view.transparent_bg = true
		view.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		var rect := ColorRect.new()
		rect.material = _pen
		view.add_child(rect)
		add_child(view)
		_views.append(view)
		_rects.append(rect)


## Draws the next panorama at once, for a sky that has jumped to another hour or place.
func redraw() -> void:
	_whole = true


## The same clouds hang over the other side of the seam.
func cross(by: Vector3) -> void:
	for k in _eyes.size():
		_eyes[k] += by


func advance(eye: Vector3, drift: Vector2, time: float) -> void:
	if weather == null:
		return
	# A minimised window draws nothing: strips asked for meanwhile would be lost.
	if not DisplayServer.window_can_draw():
		_whole = true
		return
	if eye.distance_to(_eyes[_after]) > JUMP:
		_whole = true
	if not _whole and _strip == STRIPS:
		_before = _after
		_after = _drawn
	if _whole or _strip == STRIPS:
		_drawn = range(3).filter(func(k: int) -> bool: return k != _before and k != _after)[0]
		_begin(eye, drift, time)
	var wide := SIZE.x if _whole else SIZE.x / STRIPS
	_rects[_drawn].position = Vector2(_strip * wide, 0)
	_rects[_drawn].size = Vector2(wide, SIZE.y)
	_views[_drawn].render_target_update_mode = SubViewport.UPDATE_ONCE
	if _whole:
		_before = _drawn
		_after = _drawn
		_strip = STRIPS
		_whole = false
	else:
		_strip += 1
	_show("before", _before, drift)
	_show("after", _after, drift)
	_sky.set_shader_parameter("clouds_mix", float(_strip) / STRIPS)


## Keeps the moment that the next panorama shows.
func _begin(eye: Vector3, drift: Vector2, time: float) -> void:
	_strip = 0
	_eyes[_drawn] = eye
	_drifts[_drawn] = drift
	if _weather == null:
		_weather = ImageTexture.create_from_image(weather)
		_pen.set_shader_parameter("weather", _weather)
	else:
		_weather.update(weather)
	_pen.set_shader_parameter("eye", eye)
	_pen.set_shader_parameter("light_direction", light)
	_pen.set_shader_parameter("moon_direction", moon)
	_pen.set_shader_parameter("haze", haze)
	_pen.set_shader_parameter("drift", drift)
	_pen.set_shader_parameter("moment", time)


func _show(which: String, k: int, drift: Vector2) -> void:
	_sky.set_shader_parameter("clouds_" + which, _views[k].get_texture())
	_sky.set_shader_parameter("from_" + which, _eyes[k])
	_sky.set_shader_parameter("way_" + which, drift - _drifts[k])
