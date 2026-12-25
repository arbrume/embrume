## The curved horizon: pictures of boats, islands and mountains from near and far, by radius.
##
## Run with `-- --new --who=man --script=res://checks/horizon.gd --pictures=FOLDER`; add
## `--radii=0,80000` to compare others, 0 for a flat world, and `--parts=near,boats` for some parts.
extends "res://checks/play.gd"

var _radii: Array[float] = [80000.0]
var _summit := Vector3.ZERO


func run(main: Node) -> void:
	parts = ["near", "boats", "islands", "summit", "light"]
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--radii="):
			_radii.assign(Array(argument.trim_prefix("--radii=").split(",")).map(func(r: String) -> float: return float(r) if float(r) > 0.0 else 1e12))
	main.playing = false
	main.hud.visible = false
	main.player.visible = false
	main.player.put_away()
	main.sky.speed = 0.0
	_summit = main.beacon.position
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	super.run(main)


## Sets the eye, then keeps one picture for each radius, and prints the time of the graphics card.
func see(title: String, from: Vector3, to: Vector3, hour: float, angle := 65.0) -> void:
	var camera: Camera3D = game.camera
	camera.fov = angle
	camera.look_at_from_position(from, to)
	game.sky.hours = hour
	for radius in _radii:
		Horizon.radius = radius
		game.sky.settle(from)
		game.landscape.sea.blow(game.sky.weather.at(from.x, from.z, hour).wind, 4000.0)
		await wait(3.0)
		while not game.landscape.forest.settled():
			await get_tree().process_frame
		var spent := 0.0
		for k in 60:
			await get_tree().process_frame
			spent += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
		var name_now := "%s-%s" % [title, "flat" if radius > 1e9 else str(roundi(radius / 1000.0))]
		print("%-18s gpu %.2f ms" % [name_now, spent / 60.0])
		await picture(name_now)
	Horizon.radius = _radii[-1]


## A calm fair day at an hour.
func fair(at: Vector3, hour: float) -> float:
	var best := hour
	var score := INF
	for day in 100:
		var w: Dictionary = game.sky.weather.at(at.x, at.z, day * 24.0 + hour)
		var worth: float = absf(w.cover - 0.35) * 8.0 + w.rain * 4.0 + w.fog * 10.0 + w.wind.length() * 0.3
		if worth < score:
			score = worth
			best = day * 24.0 + hour
	return best


func near() -> void:
	var home: Vector3 = game.crafting.home
	await see("near-beach", home + Vector3(0, 1.7, 0), home + Vector3(0, 1.5, -8), fair(home, 10.0))
	# The densest wood about the beach, with room for the eye.
	var wood := home
	var most := 0
	for k in 600:
		var p := home + Vector3(cos(k * 2.4), 0, sin(k * 2.4)) * sqrt(k) * 25.0
		var trees: int = game.world.trees_near(p.x, p.z, 25.0).size()
		if trees > most and game.world.height(p.x, p.z) > 3.0 and game.world.trees_near(p.x, p.z, 2.0).is_empty():
			most = trees
			wood = p
	wood.y = game.world.height(wood.x, wood.z) + 1.7
	await see("near-wood", wood, wood + Vector3(-5, 0.3, 8), fair(wood, 10.5))


## The way from a place with the longest open water, and its length.
func open_water(from: Vector3) -> Vector3:
	var best := Vector3.ZERO
	for a in 48:
		var way := Vector3(cos(a * TAU / 48), 0, sin(a * TAU / 48))
		var reach := 0.0
		while reach < 7000.0 and game.world.height(from.x + way.x * (reach + 40.0), from.z + way.z * (reach + 40.0)) < -1.0:
			reach += 40.0
		if reach > best.length():
			best = way * reach
	return best


## The place near the first beach over water with the longest view of the sea.
func at_sea() -> Array:
	var from := Vector3.ZERO
	var way := Vector3.ZERO
	for k in 400:
		var p: Vector3 = game.crafting.home + Vector3(cos(k * 2.4), 0, sin(k * 2.4)) * sqrt(k) * 200.0
		if absf(p.x) > 7000.0 or absf(p.z) > 7000.0 or game.world.height(p.x, p.z) > -3.0:
			continue
		var here := open_water(p)
		if here.length() > way.length():
			from = Vector3(p.x, 0, p.z)
			way = here
	return [from, way]


## Boats of the same kind farther and farther out, seen from a deck through a long lens.
func boats() -> void:
	var sea := at_sea()
	var ahead: Vector3 = sea[1].normalized()
	var aside := Vector3.UP.cross(ahead)
	print("open water: %.0f m" % sea[1].length())
	var hour := fair(sea[0], 10.0)
	var far := [200.0, 450.0, 800.0, 1200.0, 1700.0]
	for k in far.size():
		var boat: Boat = game.crafting.launch("karve", Pieces.OAK, sea[0] + ahead * far[k] + aside * (k - 2) * far[k] * 0.07 + Vector3(0, -0.4, 0), atan2(-aside.x, -aside.z))
		boat.process_mode = Node.PROCESS_MODE_DISABLED
		boat.sail = 1.0
		boat._cloth.set_shader_parameter("furled", 0.0)
		boat._cloth.set_shader_parameter("fill", 0.6)
	var eye: Vector3 = sea[0] + Vector3(0, 2.5, 0)
	await see("boats", eye, eye + ahead * 100.0, hour, 14.0)
	await see("boats-wide", eye, eye + ahead * 100.0, hour)


## The first island from the sea, nearer and nearer.
func islands() -> void:
	var out := Vector3.ZERO
	for a in 48:
		var way := Vector3(cos(a * TAU / 48), 0, sin(a * TAU / 48))
		var p := _summit
		var wet := 0.0
		while wet < 7000.0 and absf(p.x) < 8000.0 and absf(p.z) < 8000.0:
			p += way * 50.0
			wet = wet + 50.0 if game.world.height(p.x, p.z) < -3.0 else 0.0
			if wet > 1000.0 and p.distance_to(_summit) > out.length():
				out = (p - _summit) * Vector3(1, 0, 1)
	print("light on %.0f m, seen from %.0f m" % [_summit.y, out.length()])
	for share: float in [1.0, 0.7]:
		var eye := _summit + out * share
		eye.y = maxf(game.world.height(eye.x, eye.z), 0.0) + 2.5
		await see("island-%.0f" % (out.length() * share), eye, Vector3(_summit.x, 40.0, _summit.z), fair(eye, 10.0), 40.0)


## The view from the highest place of the map.
func summit() -> void:
	var top := Vector3.ZERO
	for j in 512:
		for i in 1024:
			var x := (i - 511.5) * 32.0
			var z := (j - 255.5) * 32.0
			var y: float = game.world.height(x, z)
			if y > top.y:
				top = Vector3(x, y, z)
	print("summit at %.0f m" % top.y)
	var eye := top + Vector3(0, 45, 0)
	await see("summit", eye, eye + Vector3(-top.x, -top.length() * 0.12, -top.z), fair(eye, 10.0), 75.0)
	# Over the seam, where the ground is drawn farther than half the world away.
	await see("summit-seam", eye, eye + Vector3(signf(top.x), -0.05, 0) * 1000.0, fair(eye, 10.0), 75.0)


## The light at night, from the beach and from the sea.
func light() -> void:
	var home: Vector3 = game.crafting.home
	await see("light-beach", home + Vector3(0, 1.7, 0), _summit + Vector3(0, 250, 0), fair(home, 23.5))
	var out := (home - _summit) * Vector3(1, 0, 1)
	for far: float in [4000.0, 7000.0]:
		var best := Vector3.INF
		for a in 48:
			var p := _summit + Vector3(cos(a * TAU / 48), 0, sin(a * TAU / 48)) * far
			if absf(p.x) < 8000.0 and absf(p.z) < 8000.0 and game.world.height(p.x, p.z) < -2.0 and (best == Vector3.INF or p.distance_to(home) < best.distance_to(home)):
				best = p
		if best != Vector3.INF:
			var eye := Vector3(best.x, 2.5, best.z)
			await see("light-%.0f" % far, eye, Vector3(_summit.x, 150.0, _summit.z), fair(eye, 23.5))
			print("in sight: %s, from the beach %.0f m" % [game.beacon.in_sight(eye), out.length()])
