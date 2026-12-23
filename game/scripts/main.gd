## Starts the game: loads the world, then runs the sky, the landscape and the player.
##
## Options after `--`: `--world=FOLDER`, `--data=FOLDER`, and for pictures
## `--shot=x,z,height,yaw,pitch,hour,FILE` (repeated; yaw 0 looks north).
extends Node3D

var data := "C:/rivebrume/data"
var folder := "C:/rivebrume/worlds/w7"
var world := RiveWorld.new()
var sky := Sky3D.new()
var landscape := Landscape.new()
var camera := Camera3D.new()
var time := 0.0
var _shots: Array[PackedStringArray] = []


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.split("=", true, 1)
		match parts[0]:
			"--world": folder = parts[1]
			"--data": data = parts[1]
			"--shot": _shots.append(parts[1].split(","))
	if not world.open(folder):
		get_tree().quit(1)
		return
	add_child(sky)
	sky.setup(world.seed())
	add_child(landscape)
	if not landscape.setup(world, data):
		get_tree().quit(1)
		return
	camera.far = 40000.0
	camera.near = 0.12
	camera.fov = 65.0
	add_child(camera)
	camera.make_current()
	if not _shots.is_empty():
		_take_pictures()


func _process(delta: float) -> void:
	if landscape.world == null:
		return
	time += delta
	sky.advance(delta, camera.global_position, world, time)
	landscape.sea.blow(sky.wind, delta * maxf(sky.speed, 1.0))
	landscape.follow(camera, time)


func _take_pictures() -> void:
	sky.speed = 0.0
	for s in _shots:
		var x := float(s[0])
		var z := float(s[1])
		camera.global_position = Vector3(x, maxf(world.height(x, z), 0.0) + float(s[2]), z)
		camera.rotation_degrees = Vector3(float(s[4]), -float(s[3]), 0)
		sky.hours = float(s[5])
		sky.settle(camera.global_position)
		landscape.sea.blow(sky.weather.at(x, z, sky.hours).wind, 4000.0)
		for k in 20:
			await get_tree().process_frame
		while not landscape.forest.settled():
			await get_tree().process_frame
		var start := Time.get_ticks_usec()
		for k in 60:
			await get_tree().process_frame
		var each := (Time.get_ticks_usec() - start) / 60000.0
		get_viewport().get_texture().get_image().save_png(s[6])
		print("%s: %.1f ms a frame, %s, %s" % [s[6], each, landscape.forest.statistics(), sky.here])
	get_tree().quit()
