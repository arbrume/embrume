## The limestone coast of the first island: the beach where one wakes, faces that nobody walks into,
## caves with a floor, water up to the rock, boats that it stops, and the time that it takes to draw.
##
## Run with `-- --new --who=man --script=res://checks/cliffs.gd`; `--parts=see --pictures=FOLDER` shows it.
extends "res://checks/ice.gd"

var rock: EmbrumeCrag


func run(main: Node) -> void:
	parts = ["beach", "faces", "caves", "falls", "swimmer", "boats", "camera", "cost"]
	called = "cliffs"
	game = main
	rock = game.landscape.crags.rock
	check(game.landscape.crags.there, "this world has cliffs")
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


func beach() -> void:
	var home: Vector3 = game.crafting.home
	check(home == game.world.start(), "one wakes on the beach that the world names, %s" % home)
	check(game.landscape.footing(home) == "sand" and absf(game.landscape.ground_at(home) - home.y) < 0.3, "on sand, %.2f m from its height" % (game.landscape.ground_at(home) - home.y))
	var high := 0.0
	for k in 400:
		var at := home + Vector3(cos(k * 2.4), 0, sin(k * 2.4)) * sqrt(k) * 6.0
		high = maxf(high, game.world.height(at.x, at.z))
	check(high > 15.0, "land up to %.0f m within 120 m" % high)


## Places at the foot of the faces, on sand or in the sea, as far apart as `count` asks for.
func feet(count: int, low: float, high: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var frame := rock.frame()
	var step := 4.0
	var found: Array[Vector3] = []
	for j in int(frame.w / step):
		for i in int(frame.z / step):
			var at := Vector3(frame.x + i * step, 0, frame.y + j * step)
			var bed: float = game.world.bed(at.x, at.z)
			if rock.holds(at) and bed > low and bed < high and game.world.height(at.x, at.z) - bed < 0.5:
				at.y = bed
				var near := range(8).any(func(k: int) -> bool: return game.world.height(at.x + 7.0 * cos(k * PI / 4), at.z + 7.0 * sin(k * PI / 4)) > bed + 8.0)
				if near:
					found.append(at)
	for k in count:
		if not found.is_empty():
			out.append(found[k * found.size() / count])
	return out


## Walks as `Player._walk` does, without its muscles: how deep in the rock it came at worst, and the
## highest step it was lifted.
func _stroll(from: Vector3, way: Vector3, steps: int) -> Array[float]:
	var at := from
	var deep := INF
	var lift := 0.0
	for k in steps:
		var next: Vector3 = game.landscape.rest(at + way * 0.09)
		next.y = next.y if next.y > at.y - 0.45 else at.y - 0.2
		next = rock.push_out(next) if rock.holds(next) else next
		lift = maxf(lift, next.y - at.y)
		at = next
		deep = minf(deep, rock.clearance(at + Vector3.UP * 1.1) if rock.holds(at) else INF)
	return [deep, lift, at.distance_to(from)]


func faces() -> void:
	var from := feet(60, 0.2, 3.0)
	check(from.size() == 60, "places at the foot of the faces")
	var deep := INF
	var lift := 0.0
	var through := 0
	for at in from:
		for k in 8:
			var went := _stroll(at, Vector3(cos(k * PI / 4), 0, sin(k * PI / 4)), 160)
			deep = minf(deep, went[0])
			lift = maxf(lift, went[1])
			through += int(went[0] < 0.0)
	check(through < 5, "480 walks from the foot: %d came into the rock, %.2f m at the deepest" % [through, -deep])
	check(lift < 0.56, "no step lifts one more than %.2f m" % lift)


## Places under a roof where one can stand on dry ground.
func hollows() -> Array[Vector3]:
	var out: Array[Vector3] = []
	var frame := rock.frame()
	for j in int(frame.w / 2.0):
		for i in int(frame.z / 2.0):
			var at := Vector3(frame.x + i * 2.0, 0, frame.y + j * 2.0)
			var bed: float = game.world.bed(at.x, at.z)
			if bed > 0.3 and bed < 5.0 and game.world.height(at.x, at.z) > bed + 6.0:
				at.y = bed + 0.1
				if rock.clearance(at + Vector3.UP * 1.1) > 1.0:
					out.append(at)
	return out


func caves() -> void:
	var dry := hollows()
	check(dry.size() > 20, "%d m2 of dry cave floor" % (dry.size() * 4))
	var player: Player = game.player
	for k in mini(3, dry.size()):
		var at := dry[(k * 2 + 1) * dry.size() / 6]
		player.position = at
		player.velocity = Vector3.ZERO
		await wait(0.5)
		var up: float = game.world.height(at.x, at.z)
		check(absf(player.position.y - at.y) < 0.8, "stands in a cave at %s, %.0f m under the top" % [player.position, up - player.position.y])
		await picture("cave%d" % k)


func falls() -> void:
	var player: Player = game.player
	var foot := feet(9, 0.5, 3.0)[4]
	player.position = foot + Vector3.UP * 9.0
	player.velocity = Vector3.ZERO
	var health: float = player.health
	await wait(3.0)
	check(absf(player.position.y - game.landscape.ground_at(player.position)) < 0.1 and player.position.y < foot.y + 3.0, "fell to the foot of the face, %.1f to %.1f m" % [foot.y + 9.0, player.position.y])
	check(player.health < health, "and it hurt: health %.0f to %.0f" % [health, player.health])
	player.health = 100.0


func swimmer() -> void:
	var player: Player = game.player
	var worst := INF
	var out := 0
	var from := feet(4, -9.0, -2.4)
	for at in from:
		player.position = Vector3(at.x, -1.4, at.z)
		player.velocity = Vector3.ZERO
		Input.action_press("forward")
		for k in 40:
			player.stamina = 80.0
			player.warmth = 80.0
			player.yaw = k / 10 * PI / 2
			await wait(0.1)
			worst = minf(worst, rock.clearance(player.position + Vector3.UP * 0.9))
			out += int(player.position.y > 1.5)
		Input.action_release("forward")
	check(from.size() == 4 and worst > 0.0 and out == 0, "swims at the faces and stays %.2f m out of them, %d times on top" % [worst, out])
	player.position = game.crafting.home
	player.velocity = Vector3.ZERO


## Drives boats at the faces for a quarter of a minute.
func boats() -> void:
	var fleet: Array = []
	for at in feet(12, -9.0, -2.0):
		var way := Vector3.ZERO
		for k in 16:
			var d := Vector3(cos(k * PI / 8), 0, sin(k * PI / 8))
			way += d * maxf(-game.world.height(at.x + 30.0 * d.x, at.z + 30.0 * d.z), 0.0)
		way = way.normalized()
		var place: Vector3 = at + way * 30.0
		if game.world.height(place.x, place.z) > -2.5:
			continue
		var kind := "karve" if fleet.size() % 2 else "dugout"
		fleet.append([game.crafting.launch(kind, Pieces.OAK, Vector3(place.x, 0.3, place.z), atan2(way.x, way.z)), place])
	check(fleet.size() >= 3, "%d boats before the faces" % fleet.size())
	var deep := INF
	for k in 30:
		await wait(0.5)
		for one: Array in fleet:
			var boat: Boat = one[0]
			boat.apply_central_impulse(-boat.global_basis.z * boat.mass * 0.5)
			deep = minf(deep, rock.clearance(boat.global_position + Vector3.UP * 0.4) if rock.holds(boat.global_position) else INF)
	for one: Array in fleet:
		var boat: Boat = one[0]
		var at := boat.global_position
		print("      %s went %.0f m, at %s, %.1f m/s" % [boat.kind, at.distance_to(one[1]), at, boat.linear_velocity.length()])
		check(at.y > -2.0 and at.y < 2.0 and boat.linear_velocity.length() < 12.0, "the %s still floats" % boat.kind)
	check(deep > -0.3, "no hull came into the rock, %.2f m from it at the nearest" % deep)


func camera() -> void:
	var player: Player = game.player
	var third: bool = player.third
	player.third = true
	var worst := INF
	for at in feet(8, 0.6, 3.0) + hollows().slice(0, 40, 10):
		player.position = at
		player.velocity = Vector3.ZERO
		for k in 8:
			player.yaw = k * PI / 4
			player.pitch = 0.3 if k % 2 else -0.3
			await wait(0.12)
			var eye_at: Vector3 = game.camera.global_position
			worst = minf(worst, rock.clearance(eye_at) if rock.holds(eye_at) else INF)
	player.third = third
	check(worst > 0.0, "the camera stays %.2f m out of the rock" % worst)


## Time of the graphics card with and without the cliffs, from the beach.
func cost() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var view := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view, true)
	game.player.position = game.crafting.home
	var took: Array[float] = []
	for shown: bool in [true, false]:
		game.landscape.crags.visible = shown
		await wait(1.0)
		var sum := 0.0
		for k in 60:
			await get_tree().process_frame
			sum += RenderingServer.viewport_get_measured_render_time_gpu(view)
		took.append(sum / 60.0)
	game.landscape.crags.visible = true
	print("      %.2f ms of the graphics card, %.2f without the cliffs" % took)


func _toward(from: Vector3, to: Vector3) -> Array:
	var d := to - from
	return [from.x, from.y, from.z, rad_to_deg(atan2(d.x, -d.z)), rad_to_deg(atan2(d.y, Vector2(d.x, d.z).length()))]


## The beach both ways, the coast from boats and from the air, the edge, and a cave.
func see() -> void:
	var home: Vector3 = game.crafting.home
	var frame := rock.frame()
	var middle := Vector3(frame.x + 0.5 * frame.z, 8, frame.y + 0.5 * frame.w)
	var views := {}
	for k in 4:
		views["beach%d" % k] = [home.x, home.y + 1.7, home.z, k * 90.0, 4.0]
	var foot := feet(7, 0.8, 2.5)
	for k in foot.size():
		var to := Vector3.ZERO
		for j in 16:
			var d := Vector3(cos(j * PI / 8), 0, sin(j * PI / 8))
			to += d * maxf(8.0 - game.world.height(foot[k].x + 14.0 * d.x, foot[k].z + 14.0 * d.z), 0.0)
		to = to.normalized()
		var eye_at: Vector3 = foot[k] + to * 14.0
		eye_at.y = maxf(game.world.height(eye_at.x, eye_at.z), 0.3) + 1.7
		views["foot%d" % k] = _toward(eye_at, foot[k] - to * 4.0 + Vector3.UP * 7.0)
	for d: Vector2 in [Vector2(0, 900), Vector2(-700, 700), Vector2(700, 600)]:
		views["air%d_%d" % [d.x, d.y]] = _toward(middle + Vector3(d.x, 160, d.y), middle)
	await eye(views)
