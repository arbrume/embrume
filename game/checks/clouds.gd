## Measures how much the clouds flicker: `-- --new --script=res://checks/clouds.gd`.
##
## The world stands still, so any change from one picture to the next is noise. Levels are of 255.
extends Node

const FRAMES := 32
## Every so many pixels, one is followed.
const EVERY := 11

var game: Node
var failures := 0
var _folder := ""


func run(main: Node) -> void:
	game = main
	Saving.path = "user://check.json"
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--pictures="):
			_folder = argument.trim_prefix("--pictures=")
	get_window().size = Vector2i(1920, 1080)
	main.playing = false
	main.hud.visible = false
	main.sky.speed = 0.0
	main.player.visible = false
	main.player.put_away()
	main.landscape.forest.hide()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for view in _views():
		RenderingServer.viewport_set_measure_render_time(view, true)
	for cover: float in [0.35, 0.6, 0.9]:
		await _measure(cover)
	print("clouds: %s" % ("steady" if failures == 0 else "they flicker"))
	get_tree().quit(mini(failures, 1))


## The picture, then the panoramas of the clouds.
func _views() -> Array[RID]:
	var out: Array[RID] = [get_viewport().get_viewport_rid()]
	for view: SubViewport in game.sky._clouds._views:
		out.append(view.get_viewport_rid())
	return out


## Milliseconds of the graphics card for the last picture.
func _cost() -> float:
	var sum := 0.0
	var views := _views()
	for k in views.size():
		if k == 0 or k - 1 == game.sky._clouds._drawn:
			sum += RenderingServer.viewport_get_measured_render_time_gpu(views[k])
	return sum


func _measure(cover: float) -> void:
	var at: Vector3 = game.crafting.home + Vector3(0, 1.7, 0)
	var camera: Camera3D = game.camera
	camera.position = at
	camera.rotation_degrees = Vector3(24, 0, 0)
	game.sky.hours = _day(cover, at)
	game.set_process(true)
	game.sky.settle(at)
	for k in 90:
		await get_tree().process_frame
	var gpu := 0.0
	for k in 60:
		await get_tree().process_frame
		gpu += _cost()
	game.set_process(false)
	var still := await _film(0.0)
	var noise := _changes(still)
	if _folder != "":
		get_viewport().get_texture().get_image().save_png("%s/clouds_%d.png" % [_folder, roundi(cover * 100)])
	# At 20 degrees a second, against what each direction shows once at rest.
	var turning := await _film(0.33)
	if _folder != "":
		get_viewport().get_texture().get_image().save_png("%s/clouds_%d_turning.png" % [_folder, roundi(cover * 100)])
	var wrong := 0.0
	for k: int in [10, 20, 31]:
		camera.rotation_degrees.y = 0.33 * k
		for wait in 20:
			await _next()
		var rest := PackedFloat32Array()
		rest.resize(turning[k].size())
		for n in 16:
			var one := await _sample()
			for p in one.size():
				rest[p] += one[p] / 16.0
		var sum := 0.0
		for p in rest.size():
			sum += absf(rest[p] - turning[k][p])
		wrong += sum / rest.size() / 3.0
	camera.rotation_degrees.y = 0.0
	print("cover %.2f: still, mean change %.2f, worst hundredth %.2f; turning, mean error %.2f; gpu %.2f ms" % [
		game.sky.here.cover, noise.x, noise.y, wrong, gpu / 60.0])
	# Chosen by eye: the panoramas give about 0.3, clouds marched with new noise each frame 0.7 to 5.
	failures += int(noise.y > 0.6)


## Fair and cloudy days: the hour of the next hundred mornings nearest to a cover without rain.
func _day(cover: float, at: Vector3) -> float:
	var best := 10.0
	var score := INF
	for day in 100:
		var w: Dictionary = game.sky.weather.at(at.x, at.z, day * 24.0 + 10.0)
		var far: float = absf(w.cover - cover) + w.rain + w.fog
		if far < score:
			score = far
			best = day * 24.0 + 10.0
	return best


func _next() -> void:
	game.sky.advance(0.0, game.camera.position, game.world, game.time)
	await RenderingServer.frame_post_draw


func _sample() -> PackedFloat32Array:
	await _next()
	var image := get_viewport().get_texture().get_image()
	image.convert(Image.FORMAT_L8)
	var bytes := image.get_data()
	var wide := image.get_width()
	var out := PackedFloat32Array()
	# The upper half holds only sky.
	for y in range(5, image.get_height() / 2, EVERY):
		for x in range(5, wide, EVERY):
			out.append(bytes[y * wide + x])
	return out


func _film(turn: float) -> Array[PackedFloat32Array]:
	var out: Array[PackedFloat32Array] = []
	for k in FRAMES:
		game.camera.rotation_degrees.y = turn * k
		out.append(await _sample())
	return out


## Mean over the pixels of the mean change between two pictures, and its last hundredth.
func _changes(film: Array[PackedFloat32Array]) -> Vector2:
	var each := PackedFloat32Array()
	each.resize(film[0].size())
	for k in range(1, film.size()):
		for p in each.size():
			each[p] += absf(film[k][p] - film[k - 1][p]) / (film.size() - 1)
	each.sort()
	var sum := 0.0
	for v in each:
		sum += v
	return Vector2(sum / each.size(), each[int(each.size() * 0.99)])
