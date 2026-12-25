## The special places of the main islands: level, reached on foot, and marked by what stands there.
##
## Run with `-- --new --script=res://checks/sites.gd`; `--parts=sea,near --pictures=FOLDER` shows
## each from a boat 2.5 km off and from close by, `--parts=snow` the high summits.
extends "res://checks/ice.gd"


func run(main: Node) -> void:
	parts = ["ground", "ways", "walls", "sights"]
	called = "sites"
	await _begin(main)


## `run` of play.gd, without the parts of ice.gd.
func _begin(main: Node) -> void:
	game = main
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--pictures="):
			folder = argument.trim_prefix("--pictures=")
		elif argument.begins_with("--parts="):
			parts = argument.trim_prefix("--parts=").split(",")
	Saving.path = "user://check-%d.json" % OS.get_process_id()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await wait(1.0)
	for part in parts:
		await call(part)
	print("%s: %s" % [called, "all good" if failures == 0 else "%d failures" % failures])
	DirAccess.remove_absolute(Saving.path)
	get_tree().quit(mini(failures, 1))


func ground() -> void:
	var sites: Array = game.world.sites()
	check(sites.map(func(s: Dictionary) -> String: return s.id) == ["first", "boreal", "dry", "tropics", "south", "ice"], "a place on each main island")
	for s: Dictionary in sites:
		var middle: Vector3 = s.place + (s.direction * 12.0 if s.form == "cave" else Vector3.ZERO)
		var half := 8.0 if s.form == "cave" else 19.0
		var worst := 0.0
		for k in 81:
			var at := middle + Vector3((k % 9 - 4) / 4.0 * half, 0, (k / 9 - 4) / 4.0 * half)
			if s.form != "cave" or (at - s.place).dot(s.direction) > 1.0:
				worst = maxf(worst, absf(game.world.height(at.x, at.z) - s.place.y))
		var trees: int = game.world.trees_near(middle.x, middle.z, half).size()
		check(worst < 1.3 and trees == 0, "%s, %s: %.1f m off level, %d trees, biome %d" % [s.id, s.form, worst, trees, game.world.biome(s.place.x, s.place.z)])


## Looks for a way from one place to another on cells of 12 m, as a walker climbs.
func _path(from: Vector3, to: Vector3) -> float:
	const SIDE := 12.0
	var cell := func(p: Vector3) -> Vector2i: return Vector2i(roundi(p.x / SIDE), roundi(p.z / SIDE))
	var goal: Vector2i = cell.call(to)
	var steps := {cell.call(from): 0}
	var queue: Array = steps.keys()
	var next := 0
	while next < queue.size() and queue.size() < 200000:
		var here: Vector2i = queue[next]
		next += 1
		if (here - goal).length_squared() <= 2:
			return steps[here] * SIDE
		var y: float = game.world.height(here.x * SIDE, here.y * SIDE)
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var beside := here + step
			if steps.has(beside):
				continue
			var up: float = game.world.height(beside.x * SIDE, beside.y * SIDE)
			if up > 0.1 and absf(up - y) < 0.7 * SIDE:
				steps[beside] = steps[here] + 1
				queue.append(beside)
	return INF


func ways() -> void:
	for s: Dictionary in game.world.sites():
		var way := _path(s.beach, s.place)
		check(way < 6000.0, "%s: %.0f m on foot from its landing" % [s.id, way])
	var first: Dictionary = game.world.sites()[0]
	var way := _path(game.crafting.home, first.place)
	check(way < 8000.0, "%.0f m on foot from the first beach to the cave" % way)
	check(game.landscape.footing(game.crafting.home) == "sand", "the first beach is of sand, at %s" % game.crafting.home)
	var light: float = (game.beacon.position - first.mark).length()
	check(light < 120.0, "the light stands %.0f m from the summit over the cave" % light)
	# How far the ice is from the first beach, straight north.
	var z: float = game.crafting.home.z
	while EmbrumeIce.inside(game.crafting.home.x, z) < 0.0 and z > -8192.0:
		z -= 10.0
	check(game.crafting.home.z - z > 3500.0, "the ice begins %.0f m north of the first beach, at %.0f degrees" % [game.crafting.home.z - z, game.world.latitude(game.crafting.home.z).x])


## Walks at each landmark from eight sides.
func walls() -> void:
	var marks: Landmarks = game.landscape.landmarks
	check(marks.get_child_count() == 5, "five landmarks")
	for form: String in marks._solids:
		var before := Time.get_ticks_usec()
		var mesh := EmbrumeLandmark.mesh(form, Landmarks.CELL)
		print("      %s: %d triangles, cut out in %.0f ms" % [form, mesh.surface_get_array_index_len(0) / 3, (Time.get_ticks_usec() - before) / 1000.0])
	for s: Dictionary in game.world.sites():
		if s.form in ["cave", "crater"]:
			continue
		var node: Node3D = marks._solids[s.form]
		var inside := 0
		for k in 8:
			var way := Vector3(cos(k * PI / 4 + 0.2), 0, sin(k * PI / 4 + 0.2))
			var at: Vector3 = s.mark + way * 80.0
			for step in 540:
				at -= way * 0.15
				at.y = game.world.height(at.x, at.z)
				at = marks.push_out(at)
			inside += int(EmbrumeLandmark.push(s.form, node.basis.inverse() * (at - node.position), 0.3) != Vector3.ZERO)
		check(inside == 0, "%s: nobody walks into it" % s.form)


## From a boat 2.5 km off the way that a place looks: water under it, and no land in the line of sight.
func sights() -> void:
	const FAR := 2500.0
	for s: Dictionary in game.world.sites():
		if s.form == "cave":
			continue
		var boat: Vector3 = s.mark + s.direction * FAR
		var top: float = s.mark.y + s.tall
		var hidden: float = s.mark.y
		for k in range(1, 48):
			var at: Vector3 = boat.lerp(s.mark, k / 49.0)
			var d := FAR * k / 49.0
			var y: float = maxf(game.world.height(at.x, at.z), 0.0)
			# The height at the landmark that this ground hides, with the fall of the horizon.
			hidden = maxf(hidden, 2.0 + FAR * ((y - 2.0) / d + 0.5 * (FAR - d) / 80000.0))
		var depth: float = game.world.height(boat.x, boat.z)
		check(depth < -1.0 and top - hidden > 0.6 * s.tall, "%s: the upper %.0f m of %.0f show from a boat, over %.0f m of water" % [s.form, top - hidden, s.tall, -depth])


func _views(from: Callable) -> Dictionary:
	var views := {}
	for s: Dictionary in game.world.sites():
		var top: Vector3 = s.mark + Vector3.UP * s.tall * 0.5
		var at: Vector3 = from.call(s)
		var to := top - at
		var pitch := rad_to_deg(atan2(to.y, Vector2(to.x, to.z).length()))
		views[s.id] = [at.x, at.y, at.z, rad_to_deg(atan2(to.x, -to.z)), pitch]
	return views


func _show(suffix: String, from: Callable) -> void:
	var views := _views(from)
	var named := {}
	for key: String in views:
		named[key + suffix] = views[key]
	await eye(named)


func sea() -> void:
	await _show("_sea", func(s: Dictionary) -> Vector3: return Vector3(s.mark.x, 0, s.mark.z) + s.direction * 2500.0 + Vector3.UP * 3.0)


func near() -> void:
	await _show("_near", func(s: Dictionary) -> Vector3:
		var at: Vector3 = s.place + s.direction * 24.0 + Vector3(s.direction.z, 0, -s.direction.x) * 14.0
		at.y = game.world.height(at.x, at.z) + 1.7
		return at)


func above() -> void:
	await _show("_above", func(s: Dictionary) -> Vector3: return s.place + s.direction * 260.0 + Vector3.UP * 130.0)


func snow() -> void:
	await eye({"snow_north": [6200, 420, -4500, 0, -4], "snow_south": [-5600, 420, 5500, 180, -4], "first_north": [-1200, 520, -4150, 0, -6]})
