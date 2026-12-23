## Prints what each part of the picture costs in a dense forest: `--script=res://checks/cost.gd`.
extends Node


func run(main: Node) -> void:
	main.playing = false
	main.hud.visible = false
	main.player.visible = false
	main.sky.speed = 0.0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var view := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view, true)
	var panoramas: Array[SubViewport] = main.sky._clouds._views
	for p in panoramas:
		RenderingServer.viewport_set_measure_render_time(p.get_viewport_rid(), true)
	# A beech wood of the usual world.
	main.camera.global_position = Vector3(-5026.49, main.world.height(-5026.49, -1212.35) + 1.7, -1212.35)
	main.camera.rotation_degrees = Vector3(4, -210, 0)
	main.sky.hours = 10.5
	# The forest needs a moment to notice that the camera moved.
	await get_tree().create_timer(1.0).timeout
	while not main.landscape.forest.settled():
		await get_tree().process_frame
	var grass: Node3D = main.landscape.get_children().filter(func(n: Node) -> bool: return n is Grass)[0]
	var env: Environment = main.sky.environment
	var cases := {
		"everything": [func() -> void: pass, func() -> void: pass],
		"no shadows": [func() -> void: main.sky.sun.shadow_enabled = false, func() -> void: main.sky.sun.shadow_enabled = true],
		"no forest": [main.landscape.forest.hide, main.landscape.forest.show],
		"no grass": [grass.hide, grass.show],
		"no sea": [main.landscape.water.hide, main.landscape.water.show],
		"no ground": [main.landscape.ground.hide, main.landscape.ground.show],
		"no occlusion": [func() -> void: env.ssao_enabled = false, func() -> void: env.ssao_enabled = true],
		"plain sky": [func() -> void: env.background_mode = Environment.BG_COLOR, func() -> void: env.background_mode = Environment.BG_SKY],
		"FSR 2 at 67 %": [_scale.bind(0.67), _scale.bind(1.0)],
		"no antialiasing": [func() -> void: get_viewport().use_taa = false, func() -> void: get_viewport().use_taa = true],
	}
	for called: String in cases:
		cases[called][0].call()
		for k in 15:
			await get_tree().process_frame
		var gpu := 0.0
		var clouds := 0.0
		var cpu := 0.0
		var start := Time.get_ticks_usec()
		for k in 60:
			await get_tree().process_frame
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(view)
			clouds += RenderingServer.viewport_get_measured_render_time_gpu(panoramas[main.sky._clouds._drawn].get_viewport_rid())
			cpu += RenderingServer.viewport_get_measured_render_time_cpu(view)
		var whole := (Time.get_ticks_usec() - start) / 60000.0
		print("%-16s frame %5.1f ms, gpu %5.1f and clouds %4.1f, render cpu %4.1f, %5.1f M triangles, %d draws" % [called, whole, gpu / 60, clouds / 60, cpu / 60,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1e6,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
		cases[called][1].call()
	get_tree().quit()


func _scale(by: float) -> void:
	var view := get_viewport()
	view.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2 if by < 1.0 else Viewport.SCALING_3D_MODE_BILINEAR
	view.use_taa = by >= 1.0
	view.scaling_3d_scale = by
