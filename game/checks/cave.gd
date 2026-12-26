## The cave of the light: the way in, its walls, the camera, the dark, what is kept out, the den, the
## chamber and its table, and a game saved inside.
##
## Run with `-- --new --who=man --script=res://checks/cave.gd`; `--pictures=FOLDER` keeps pictures,
## `--parts=see` those of the mouth and the hall by day and at night with the time of the graphics card.
extends "res://checks/play.gd"

const STEP := 1.0 / 30.0

var cave: Cave
var player: Player


func _init() -> void:
	called = "cave"
	parts = ["place", "enter", "walls", "camera", "shelter", "refuse", "lost", "chamber", "save", "fight"]


func run(main: Node) -> void:
	cave = main.landscape.cave
	player = main.player
	if not cave.there:
		print("FAIL  no cave in this world")
		get_tree().quit(1)
		return
	# Only its own part of the check wakes the bear.
	cave.guard.process_mode = Node.PROCESS_MODE_DISABLED
	super.run(main)


func fair(hour: float) -> float:
	var best := hour
	var score := INF
	var at: Vector3 = cave.places.mouth
	for day in 60:
		var w: Dictionary = game.sky.weather.at(at.x, at.z, day * 24.0 + hour)
		var worth: float = absf(w.cover - 0.3) * 8.0 + w.rain * 4.0 + w.fog * 10.0 + w.wind.length() * 0.3
		if worth < score:
			score = worth
			best = day * 24.0 + hour
	return best


## Sets the castaway on the floor at a place of the cave.
func put(at: Vector3) -> void:
	player.position = Vector3(at.x, cave.rock.floor(at + Vector3(0, 0.3, 0)), at.z)
	player.velocity = Vector3.ZERO
	player._airborne = false
	player.advance(0.0)


func place() -> void:
	var mouth: Vector3 = cave.places.mouth
	var off: Vector3 = mouth - game.beacon.position
	print("      mouth at %s, %.0f m from the light and %.0f m below it, %.0f m from the beach" % [mouth, Vector2(off.x, off.z).length(), -off.y, mouth.distance_to(game.crafting.home)])
	var least := INF
	for k in 48:
		var p: Vector3 = cave.places.hall + Vector3(cos(k * 2.4), 0, sin(k * 2.4)) * sqrt(k / 48.0) * 14.0
		least = minf(least, game.world.height(p.x, p.z) - cave.rock.roof(p + Vector3(0, 0.5, 0)) if cave.rock.roof(p + Vector3(0, 0.5, 0)) < INF else game.world.height(p.x, p.z) - p.y - 10.0)
	check(least > 1.0, "at least %.1f m of rock over the hall" % least)
	check(game.world.trees_near(mouth.x, mouth.z, 2.0).is_empty(), "no tree in the mouth")
	check(cave.places.pillars.size() == 6 and cave.places.arena > 10.0, "a hall with %d pillars, %.1f m free about its middle" % [cave.places.pillars.size(), cave.places.arena])


## Walks with the keys from the slope before the mouth to the middle of the hall.
func enter() -> void:
	var passage: PackedVector3Array = cave.places.passage
	stand(passage[0])
	player.stamina = 100.0
	var worst := 0.0
	var lights: Array[float] = []
	var goals := Array(passage).slice(1)
	goals.append(cave.places.hall)
	Input.action_press("forward")
	for goal: Vector3 in goals:
		var left := 14.0
		while left > 0.0 and Vector2(goal.x - player.position.x, goal.z - player.position.z).length() > 0.7:
			player.yaw = atan2(player.position.x - goal.x, player.position.z - goal.z)
			await get_tree().process_frame
			left -= minf(get_process_delta_time(), 0.1)
			if cave.holds(player.position):
				worst = maxf(worst, absf(player.position.y - cave.rock.floor(player.position)))
		lights.append(cave.daylight(player.head()))
		if left <= 0.0:
			check(false, "stuck at %s on the way to %s" % [cave.rock.clearance(player.position + Vector3.UP), goal])
			break
	Input.action_release("forward")
	check(player.position.distance_to(cave.places.hall) < 1.5, "walked to the middle of the hall")
	check(worst < 0.5, "feet on the floor all the way, %.2f m off at most" % worst)
	print("      light on the way: ", lights.map(func(l: float) -> String: return "%.4f" % l))
	check(lights[0] > 0.2 and lights[-1] < 0.002, "daylight fades to nothing")
	check("cave" in game.thoughts.said, "the castaway speaks of the breathing")


## Goes at every wall from everywhere, without waiting for pictures.
func walls() -> void:
	game.playing = false
	var starts: Array[Vector3] = []
	starts.assign(Array(cave.places.passage).slice(1))
	for k in 14:
		starts.append(cave.places.hall + Vector3(cos(k * 2.4), 0, sin(k * 2.4)) * sqrt(k / 14.0) * 11.0)
	starts.append(cave.places.door - cave.places.inward * 3.0)
	var out := 0
	var least := INF
	var tries := 0
	Input.action_press("forward")
	Input.action_press("run")
	for start in starts:
		for turn in 16:
			put(start)
			if cave.rock.clearance(player.position + Vector3(0, 1.1, 0)) < 0.3:
				continue
			player.yaw = turn * TAU / 16
			for k in 90:
				player.stamina = 100.0
				player.time += STEP
				if k % 25 == 20:
					Input.action_press("jump")
				player.advance(STEP)
				Input.action_release("jump")
				tries += 1
				var y: float = player.position.y
				var open: bool = y >= game.world.height(player.position.x, player.position.z) - 0.1
				least = minf(least, cave.rock.clearance(player.position + Vector3(0, 1.1, 0)))
				if not open and (not cave.holds(player.position) or y < cave.rock.floor(player.position) - 0.3):
					out += 1
	Input.action_release("forward")
	Input.action_release("run")
	game.playing = true
	check(out == 0, "never out of the cave or under its floor in %d steps, %d wrong" % [tries, out])
	check(least > 0.12, "never closer than %.2f m to a wall with the chest" % least)
	put(cave.places.door - cave.places.inward * 3.0)


## The camera behind the castaway stays in the hollow, wherever one looks.
func camera() -> void:
	game.playing = false
	player.third = true
	var least := INF
	var behind := 0
	var count := 0
	for start: Vector3 in Array(cave.places.passage).slice(1) + [cave.places.hall, cave.places.hall + cave._aside() * 11.0, cave.places.hall - cave._aside() * 11.0]:
		for turn in 24:
			put(start)
			player.yaw = turn * TAU / 24
			player.pitch = [-0.9, -0.2, 0.0, 0.7][turn % 4]
			for k in 12:
				player.advance(STEP)
			count += 1
			behind += int(player._away > 0.0)
			least = minf(least, cave.rock.clearance(game.camera.global_position))
	player.pitch = 0.0
	game.playing = true
	check(least > 0.1, "the camera keeps %.2f m from the rock" % least)
	check(behind > count / 3, "it stands behind the castaway in %d of %d views" % [behind, count])


func shelter() -> void:
	game.sky.forced = {wind = Vector2(20, 0), rain = 12.0, cover = 1.0}
	put(cave.places.hall - cave.places.inward * 9.0)
	player.soaked = 0.0
	await wait(4.0)
	var cover: Dictionary = game.crafting.cover(player.position)
	check(cover.roof and cover.walls > 0.95, "under cover: %s" % cover)
	check(not game.rain.emitting, "no rain falls inside")
	check(player.soaked < 0.01, "clothes stay dry")
	check(game.landscape.sounds.aims.wind < -30.0 and game.landscape.sounds.aims.rain < -25.0, "the storm is faint: wind %.0f dB, rain %.0f dB" % [game.landscape.sounds.aims.wind, game.landscape.sounds.aims.rain])
	var faint: float = game.landscape.sounds.aims.wind
	check(cave._reverb.wet > 0.25, "sounds echo")
	check(player.velocity.length() < 0.1 and game.storm.against(Vector3(-1, 0, 0)) == 0.0, "no gust inside")
	check(not game.landscape.forest.visible, "the open is not drawn")
	player.bag.erase("torch")
	await wait(1.0)
	check(player._torch.light_energy < 0.01, "dark without a torch")
	player.gain("torch")
	await wait(1.0)
	check(player._torch.light_energy > 1.5, "a torch burns by day too: %s" % player.in_dark())
	stand(cave.places.passage[0])
	await wait(4.0)
	check(game.rain.emitting and game.landscape.forest.visible, "outside it still rains, and the woods are back")
	var loud: float = game.landscape.sounds.aims.wind
	check(loud > faint + 12.0, "the storm is loud again: wind %.0f dB" % loud)
	game.sky.forced = {}


func refuse() -> void:
	put(cave.places.hall)
	for need: String in ["stick", "stone", "rope", "fibre", "cloth"]:
		player.gain(need, 60)
	var before: int = game.crafting.places.size()
	game.crafting.make(recipe("campfire"))
	game.builder.open(true)
	for which: String in ["campfire", "floor"]:
		if Pieces.ALL.has(which) or Furniture.ALL.has(which):
			game.builder.pick(which)
			check(not game.builder.place(), "no %s in the cave: %s" % [which, game.builder._plan.problem])
	game.builder.open(false)
	check(game.crafting.places.size() == before, "nothing was built")


func lost() -> void:
	put(cave.places.hall + cave._aside() * 4.0)
	var at := player.position
	player.gain("stick", 5)
	player.hurt(500.0, null, "a trial")
	await wait(0.5)
	check(game.fallen.markers.size() == 1, "a bundle was left")
	var marker: Dictionary = game.fallen.markers[0]
	check(marker.at.distance_to(at) < 0.6 and not marker.afloat, "where the castaway fell, on the floor of the cave: %.2f m off" % marker.at.distance_to(at))
	await wait(2.5)
	check(absf(marker.at.y - cave.rock.floor(marker.at)) < 0.1, "it stays on the floor")
	put(marker.at + Vector3(1.4, 0, 0))
	look_at_point(marker.at + Vector3(0, 0.35, 0))
	var offer: Dictionary = player.offer()
	check(offer.has("act") and offer.text.begins_with("Take back"), "it can be taken back")
	if offer.has("act"):
		offer.act.call()
	player.health = 100.0


func _try_door() -> float:
	put(cave.places.door - cave.places.inward * 2.5)
	var way: Vector3 = cave.places.inward
	player.yaw = atan2(-way.x, -way.z)
	Input.action_press("forward")
	for k in 120:
		player.advance(STEP)
	Input.action_release("forward")
	return (player.position - cave.places.door).dot(way)


func chamber() -> void:
	game.playing = false
	# A full bag from the parts before would make the walk too slow.
	player.bag.clear()
	var above := 0
	var offered := 0
	for place: Vector3 in Array(cave.places.passage) + [cave.places.hall]:
		put(place)
		for k in 24:
			player.yaw = k * TAU / 24
			player.advance(STEP)
			above += int(game.woods.aimed(player._head, player.eye_forward()) != null)
			offered += int(player.tree_ahead() != null)
	check(above > 0 and offered == 0, "no tree of the hill can be felled from below, %d stand in the way of the eyes" % above)
	var reached := _try_door()
	check(reached < 0.0 and reached > -1.6, "the slab stops one %.1f m before it" % -reached)
	check(cave.offer(player).is_empty(), "the table is out of reach")
	game.playing = true
	put(cave.places.door - cave.places.inward * 4.0)
	look_at_point(cave.places.door + Vector3(0, 1.3, 0))
	player.gain("torch")
	await wait(1.0)
	await picture("slab")
	cave.guard.struck(2.0 * GreatBear.HEALTH, player.position)
	check(cave.opened, "the death of the bear opens the chamber")
	await wait(Cave.SINKS + 0.5)
	await picture("slab-open")
	game.playing = false
	reached = _try_door()
	game.playing = true
	check(reached > 1.5, "it sank, and one walks in: %.1f m past it" % reached)
	put(cave.places.chamber - cave.places.inward * 0.9)
	look_at_point(cave._table.global_position + Vector3(0, 0.9, 0))
	player.third = false
	await wait(1.0)
	await picture("table")
	var offer: Dictionary = player.offer()
	check(offer.has("act") and offer.text.contains("table"), "it can be read: %s" % offer.get("text", "nothing"))
	cave.read_table()
	check(cave.clue != null and game.world.height(cave.clue.x, cave.clue.z) > 0.0, "it marks land at %s" % cave.clue)
	check(cave.clue != null and Vector2(cave.clue.x - player.position.x, cave.clue.z - player.position.z).length() > 2000.0, "on another island")
	game.hud.open_map(true)
	await wait(0.5)
	await picture("map")
	game.hud.open_map(false)


func save() -> void:
	put(cave.places.hall - cave.places.inward * 5.0)
	var at := player.position
	var had := cave.written()
	check(Saving.write(game), "saved in the cave")
	stand(game.crafting.home)
	cave.restore({})
	check(cave.clue == null and not cave.opened and cave.rock.shut, "a new game has a shut chamber")
	check(Saving.read(game), "read back")
	await wait(1.0)
	check(player.position.distance_to(at) < 0.3 and cave.holds(player.position), "back at the same place inside, %.2f m off" % player.position.distance_to(at))
	check(str(cave.written()) == str(had), "chamber and clue are as they were")


func fight() -> void:
	cave.guard.process_mode = Node.PROCESS_MODE_INHERIT
	cave.restore({})
	player.health = 100.0
	player.gain("torch")
	put(cave.places.passage[5])
	await wait(1.0)
	check(not cave.fighting(), "it sleeps while one stays in the passage")
	put(cave.places.hall - cave.places.inward * 4.0)
	await wait(6.0)
	check(cave.fighting(), "it rises when one comes close")
	check(Music.mood_of({fight = cave.fighting()}) == "boss" and (game.music.mood in ["boss", ""]), "music: %s" % game.music.mood)
	await picture("fight")


## Pictures from outside and inside, each with the mean time of the graphics card.
func see() -> void:
	cave.guard.process_mode = Node.PROCESS_MODE_INHERIT
	game.playing = false
	game.hud.visible = false
	player.visible = false
	player.put_away()
	game.sky.speed = 0.0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	var mouth: Vector3 = cave.places.mouth
	var way: Vector3 = cave.places.inward
	var side := cave._aside()
	var hall: Vector3 = cave.places.hall
	var passage: PackedVector3Array = cave.places.passage
	var over := func(p: Vector3, up: float) -> Vector3: return Vector3(p.x, game.world.height(p.x, p.z) + up, p.z)
	var up := Vector3.UP
	for hour: Array in [["day", fair(10.0)], ["night", fair(23.5)]]:
		await _shot("out-far-%s" % hour[0], over.call(mouth - way * 28.0 + side * 9.0, 3.0), mouth + up * 2.0, hour[1], false)
		await _shot("out-near-%s" % hour[0], over.call(mouth - way * 9.0 + side * 2.0, 1.7), mouth + up * 1.6 + way * 2.0, hour[1], hour[0] == "night")
		await _shot("sill-%s" % hour[0], mouth - way * 1.5 + side * 1.0 + up * 1.7, passage[2] + up * 1.4, hour[1], true)
		await _shot("look-out-%s" % hour[0], passage[1].lerp(passage[2], 0.6) + up * 1.5, mouth + up * 1.8, hour[1], false)
	var day := fair(10.0)
	await _shot("bend", passage[2] + up * 1.7, passage[3] + up * 1.2, day, true)
	await _shot("bend-2", passage[4] + up * 1.7, passage[5] + up * 1.3, day, true)
	await _shot("hall", passage[6] + up * 1.7, hall + up * 2.0, day, true)
	await _shot("hall-dark", passage[6] + up * 1.7, hall + up * 2.0, day, false)
	await _shot("hall-wall", hall + side * 4.0 - way * 3.0 + up * 1.7, hall + side * 14.0 + up * 2.0, day, true)
	await _shot("hall-lit", hall - way * 12.0 + side * 3.0 + up * 3.5, hall + way * 6.0 + up * 1.0, day, true, 60.0)
	await _shot("heap", hall + (side * 0.62 + way * 0.36) * 10.5 + up * 1.8, hall + (side * 0.86 + way * 0.5) * 10.5, day, true)


func _shot(title: String, from: Vector3, to: Vector3, hour: float, torch: bool, reach := 14.0) -> void:
	var lens: Camera3D = game.camera
	lens.look_at_from_position(from, to)
	game.sky.hours = hour
	game.sky.settle(from)
	player._torch.omni_range = reach
	player._torch.light_energy = (2.6 if reach < 20.0 else 12.0) if torch else 0.0
	player._torch.position = Vector3(0.35, -0.1, -0.5) if reach < 20.0 else Vector3(0, 2.5, -4.0)
	await wait(4.0)
	while not game.landscape.forest.settled():
		await get_tree().process_frame
	var spent := 0.0
	for k in 60:
		await get_tree().process_frame
		spent += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
	print("      %-16s gpu %.2f ms, light %.4f" % [title, spent / 60.0, cave.daylight(from)])
	await picture(title)
