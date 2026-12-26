## Stages shots of the game for a film: each take sets its scene, moves the camera and acts.
##
## Run with `-- --new --script=res://checks/film.gd --takes=NAME --who=man`. With `--stills=FOLDER`
## it saves pictures of the start, the middle and the end; otherwise it prints the frames of
## each take, to be cut out of what `--write-movie` writes.
extends "res://checks/play.gd"

const Gallery := preload("res://checks/gallery.gd")

## What the player is filmed by for its own sake: the picture itself comes from elsewhere.
var _second := Camera3D.new()
var _places := Gallery.new()
var _lens := Callable()
var _clock := 0.0
var _rolling := false
var _stills := ""


func run(main: Node) -> void:
	game = main
	var takes: PackedStringArray = []
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--takes="):
			takes = argument.trim_prefix("--takes=").split(",")
		elif argument.begins_with("--stills="):
			_stills = argument.trim_prefix("--stills=")
	Saving.path = "user://film-%d.json" % OS.get_process_id()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	game.menu.values.third = true
	game.hud.visible = false
	game.sky.speed = 0.0
	game.thoughts.said.assign(Thoughts.LINES.keys())
	game.music.process_mode = Node.PROCESS_MODE_DISABLED
	_places._main = game
	_places._world = game.world
	var player: Player = game.player
	game.add_child(_second)
	player.camera = _second
	for part: Node3D in [player._hand, player._torch]:
		part.reparent(_second, false)
	await wait(0.5)
	for take in takes:
		_lens = Callable()
		await call(take)
	get_tree().quit()


func _process(delta: float) -> void:
	if _rolling:
		_clock += delta
	if _lens.is_valid():
		_lens.call(_clock)


func frame() -> int:
	return Engine.get_frames_drawn()


## Films for some seconds once everything in sight is there; `act` begins with the picture.
func roll(title: String, seconds: float, lens: Callable, act := Callable()) -> void:
	var eye: CameraAttributesPractical = game.camera.attributes
	_clock = 0.0
	_rolling = false
	_lens = lens
	eye.auto_exposure_speed = 12.0
	game.hud.visible = title == "craft"
	await wait(1.5)
	for k in 1200:
		if game.landscape.forest.settled():
			break
		await get_tree().process_frame
	await wait(1.0)
	eye.auto_exposure_speed = 1.6
	_rolling = true
	var first := frame()
	if act.is_valid():
		act.call()
	for share: float in [0.04, 0.5, 0.96]:
		while _clock < seconds * share:
			await get_tree().process_frame
		if _stills != "":
			get_viewport().get_texture().get_image().save_png("%s/%s-%d.png" % [_stills, title, roundi(share * 100)])
	while _clock < seconds:
		await get_tree().process_frame
	print("TAKE %s %d %d" % [title, first, frame()])
	_rolling = false


func film(from: Vector3, to: Vector3, angle := 45.0) -> void:
	game.camera.fov = angle
	game.camera.look_at_from_position(from, to)


static func ease_in_out(t: float) -> float:
	return smoothstep(0.0, 1.0, clampf(t, 0.0, 1.0))


## A place over the ground, or over the water where that is higher.
func over(at: Vector3, tall: float) -> Vector3:
	return Vector3(at.x, maxf(game.world.height(at.x, at.z), 0.0) + tall, at.z)


static func way(yaw: float) -> Vector3:
	return Vector3(-sin(yaw), 0, -cos(yaw))


static func yaw_of(to: Vector3) -> float:
	return atan2(-to.x, -to.z)


func face(to: Vector3) -> void:
	game.player.yaw = yaw_of(to)
	game.player.pitch = 0.0
	game.player._facing = game.player.yaw


## The weather and the hour at a place, and a sea that had time to follow the wind.
func weather(at: Vector3, kind: String, hour: float) -> void:
	game.sky.hours = _storm(at, hour) if kind == "storm" else _places._wait_for(kind, at.x, at.z, hour)
	game.sky.settle(at)
	game.landscape.sea.blow(game.sky.weather.at(at.x, at.z, game.sky.hours).wind, 6000.0)


## Like that of `play.gd`, from the eyes of the player and not from the lens.
func look_at_point(at: Vector3) -> void:
	var player: Player = game.player
	for k in 6:
		var to: Vector3 = at - (player.position + Vector3(0, Player.EYES, 0) if k == 0 else _second.global_position)
		player.yaw = yaw_of(to)
		player.pitch = atan2(to.y, Vector2(to.x, to.z).length())
		player.advance(0.0)


## The day within reach with the darkest sky and a strong wind at some hour.
func _storm(at: Vector3, hour: float) -> float:
	var best := hour
	var score := -INF
	for day in 200:
		var w: Dictionary = game.sky.weather.at(at.x, at.z, day * 24.0 + hour)
		var worth: float = minf(w.wind.length(), 18.0) + 1.5 * minf(w.rain, 6.0) + 22.0 * w.cover + 12.0 * w.layer - 20.0 * w.fog
		if worth > score:
			score = worth
			best = day * 24.0 + hour
	return best


## Level ground without a trunk within `room` meters, a wood around it.
func glade(room: float) -> Vector3:
	var best := Vector3.INF
	var score := -INF
	for k in 16000:
		var p: Vector3 = game.crafting.home + Vector3(cos(k * 2.4), 0, sin(k * 2.4)) * sqrt(k) * 18.0
		p.y = game.world.height(p.x, p.z)
		if p.y < 2.5 or p.y > 90.0 or game.world.normal(p.x, p.z).y < 0.985 or game.world.ground(p.x, p.z).w > 8.0:
			continue
		var within := 0.0
		for t: Vector4 in game.world.trees_near(p.x, p.z, room):
			within += 1.0 + t.z * 0.2
		if within > 8.0:
			continue
		var steep := 0.0
		for j in 8:
			steep = maxf(steep, absf(game.world.height(p.x + cos(j * TAU / 8) * 5.0, p.z + sin(j * TAU / 8) * 5.0) - p.y))
		var worth: float = minf(game.world.trees_near(p.x, p.z, room + 16.0).size(), 14) * 0.3 - within - steep * 4.0 - k * 0.0002
		if worth > score:
			score = worth
			best = p
	print("glade ", best, " ", score)
	return best


func species_named(called: String) -> int:
	for k in 60:
		if game.world.species(k).name == called:
			return k
	return Pieces.OAK


func hold(action: String, on := true) -> void:
	if on:
		Input.action_press(action)
	else:
		Input.action_release(action)


## From the first beach toward the water, level.
func seaward() -> Vector3:
	return ((water() - game.crafting.home) * Vector3(1, 0, 1)).normalized()


## The first place along a way where the ground is at some height.
func reach(from: Vector3, along: Vector3, tall: float) -> Vector3:
	for k in 200:
		var at := from + along * k * 0.25
		if game.world.height(at.x, at.z) < tall:
			return over(at, 0.0)
	return from


## A straight way free of trunks through a wood: its start, and its direction in `y` as a yaw.
func lane(from: Vector3, long: float, least: int, biomes: Array) -> Array:
	var best := []
	var score := -INF
	for k in 5000:
		var p := from + Vector3(cos(k * 2.4), 0, sin(k * 2.4)) * sqrt(k) * 9.0
		p.y = game.world.height(p.x, p.z)
		if p.y < 4.0 or not game.world.biome(p.x, p.z) in biomes or game.world.normal(p.x, p.z).y < 0.95:
			continue
		var near: PackedVector4Array = game.world.trees_near(p.x, p.z, 30.0)
		var tall := 0
		for t in near:
			tall += int(t.z > 12.0)
		if tall < least:
			continue
		for a in 8:
			var along := way(a * TAU / 8)
			var clear := true
			for t in near:
				var off := Vector3(t.x - p.x, 0, t.y - p.z)
				var ahead := off.dot(along)
				if ahead > -4.0 and ahead < long and (off - along * ahead).length() < 1.5:
					clear = false
					break
			var end := p + along * long
			var worth: float = tall * 0.2 - absf(game.world.height(end.x, end.z) - p.y) - k * 0.002
			if clear and worth > score:
				score = worth
				best = [p, a * TAU / 8]
	return best


func aboard(kind: String, at: Vector3, yaw: float, sail: float) -> Boat:
	var boat: Boat = game.crafting.launch(kind, Pieces.OAK if kind != "raft" else species_named("Scots pine"), Vector3(at.x, 0.3, at.z), yaw)
	boat.sail = sail
	game.player.board(boat)
	return boat


# ---- on the beach ----


func waking() -> void:
	weather(game.crafting.home, "fair", 9.0)
	await wait(2.0)
	game._wake()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var first := frame()
	for moment: float in [6.5, 12.5, 16.0, 20.0]:
		while is_instance_valid(game._waking) and game._waking._time < moment:
			await get_tree().process_frame
		if _stills != "":
			get_viewport().get_texture().get_image().save_png("%s/waking-%d.png" % [_stills, moment])
	print("TAKE waking %d %d" % [first, frame()])
	game.playing = true


func shore() -> void:
	var out := seaward()
	var side := out.cross(Vector3.UP)
	weather(game.crafting.home, "fair", 9.5)
	var at := reach(game.crafting.home, out, 0.35)
	stand(at)
	face(out)
	await roll("shore", 9.0, func(t: float) -> void:
		var turn := lerpf(0.55, 1.25, ease_in_out(t / 9.0))
		var from := at + (out * cos(turn) + side * sin(turn)) * lerpf(3.4, 2.7, t / 9.0)
		film(over(from, 0.0) * Vector3(1, 0, 1) + Vector3(0, at.y + 1.25, 0), at + Vector3(0, 1.35, 0), 42.0))


func alone() -> void:
	var out := seaward()
	var side := out.cross(Vector3.UP)
	weather(game.crafting.home, "fair", 10.5)
	var at := reach(game.crafting.home, out, 0.9)
	stand(at)
	face(side)
	hold("forward")
	await roll("alone", 9.0, func(t: float) -> void:
		film(over(at - side * 26.0 - out * 2.0, 5.0 + t * 0.9), at + side * (10.0 + t * 1.5) + Vector3(0, 1.0, 0), 34.0))
	hold("forward", false)


func rise() -> void:
	var out := seaward()
	weather(game.crafting.home, "fair", 9.0)
	var at := reach(game.crafting.home, out, 0.6)
	stand(at)
	face(-out)
	await roll("rise", 8.0, func(t: float) -> void:
		var up := pow(ease_in_out(t / 9.0), 1.6)
		film(at + out * lerpf(4.0, 90.0, up) + Vector3(0, lerpf(1.8, 75.0, up), 0), at - out * lerpf(0.0, 80.0, up) + Vector3(0, 1.4 + 14.0 * up, 0), 50.0))


func islands() -> void:
	var at := _places._place("sea")
	game.playing = false
	game.player.visible = false
	weather(Vector3(at.x, 0, at.y), "fair", 9.5)
	var yaw := -deg_to_rad(at.z)
	await roll("islands", 9.0, func(t: float) -> void:
		var from := Vector3(at.x, 420.0 + t * 6.0, at.y) + way(yaw) * t * 14.0
		film(from, from + way(yaw + 0.02 * t) * 100.0 + Vector3(0, -23.0, 0), 58.0))
	game.playing = true
	game.player.visible = true


# ---- living ----


func woods() -> void:
	var l := lane(game.crafting.home, 24.0, 14, [5])
	print("lane ", l)
	var along := way(l[1])
	var side := along.cross(Vector3.UP)
	weather(l[0], "fair", 10.0)
	stand(l[0])
	face(along)
	hold("forward")
	await roll("woods", 9.0, func(t: float) -> void:
		var man: Vector3 = game.player.position
		film(over(man - along * 3.6 + side * 0.7, 1.0), man + along * 4.0 + Vector3(0, 1.9, 0), 55.0))
	hold("forward", false)


func pluck() -> void:
	var player: Player = game.player
	weather(game.crafting.home, "fair", 10.0)
	stand(game.crafting.home)
	await wait(1.5)
	var at := Vector3.INF
	for cell: Variant in game.gathering._shown:
		var here: Vector3 = game.gathering._shown[cell].global_position
		if game.gathering.kind_of(cell) in ["stick", "flint"] and (at == Vector3.INF or here.distance_to(player.position) < at.distance_to(player.position)):
			at = here
	var sun: Vector3 = game.sky.sun_direction(45.0, game.sky.hours)
	var lit := Vector3(sun.x, 0, sun.z).normalized()
	stand(at - lit.rotated(Vector3.UP, 1.3) * 2.6)
	face(at - player.position)
	var act := func() -> void:
		hold("forward")
		while player.position.distance_to(at) > 1.0 and _clock < 3.0:
			await get_tree().process_frame
		hold("forward", false)
		await wait(0.3)
		player.body.act("gather")
		await wait(0.5)
		for cell: Variant in game.gathering._shown.keys():
			if game.gathering._shown[cell].global_position.distance_to(at) < 0.1:
				game.gathering.take(cell)
				game.landscape.sounds.pick()
				break
	await roll("pluck", 5.0, func(t: float) -> void:
		film(over(at + lit * (3.9 - t * 0.12), 0.75), at + Vector3(0, 0.8, 0), 45.0), act)


func trees() -> void:
	var l := lane(game.crafting.home, 10.0, 20, [5])
	var along := way(l[1])
	weather(l[0], "fair", 11.0)
	stand(l[0] + along * 5.0)
	face(along)
	var at: Vector3 = game.player.position
	await roll("trees", 7.0, func(t: float) -> void:
		var up := ease_in_out((t - 0.8) / 5.5)
		film(over(at - along * 2.6, 0.55), at + along * 6.0 + Vector3(0, lerpf(1.4, 8.5, up), 0), 64.0))


func canopy() -> void:
	var l := lane(game.crafting.home, 10.0, 20, [5])
	game.playing = false
	game.player.visible = false
	weather(l[0], "fair", 17.6)
	var sun: Vector3 = game.sky.sun_direction(45.0, game.sky.hours)
	var toward := (Vector3(sun.x, 0, sun.z).normalized()).rotated(Vector3.UP, 0.9)
	await roll("canopy", 7.0, func(t: float) -> void:
		var from := over(l[0], 62.0) + toward * t * 7.0
		film(from, from + toward * 60.0 + Vector3(0, -17.0, 0), 52.0))
	game.playing = true
	game.player.visible = true


func number(key: String) -> int:
	return Items.RECIPES.find(recipe(key))


## The game as it is played: its own camera, gauges and bag.
func craft() -> void:
	var player: Player = game.player
	var out := seaward()
	weather(game.crafting.home, "fair", 10.0)
	stand(game.crafting.home)
	face(out.rotated(Vector3.UP, 0.9))
	for item: Array in [["stick", 7], ["flint", 2], ["fibre", 9], ["rope", 2], ["stone", 6], ["berries", 5], ["mussel", 3]]:
		if Items.ALL.has(item[0]):
			player.gain(item[0], item[1])
	game.hud.visible = true
	game.hud.open_bag(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	game.hud.bag.choose(number("torch"))
	var act := func() -> void:
		await wait(1.3)
		game.hud.bag.choose(number("axe"))
		await wait(2.9)
		game.hud.bag.make()
		await wait(0.9)
		game.hud.open_bag(false)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await roll("craft", 7.5, func(_t: float) -> void:
		game.camera.fov = 65.0
		game.camera.global_transform = _second.global_transform, act)
	game.hud.visible = false


func timber() -> void:
	var player: Player = game.player
	var open := glade(13.0)
	var best := {}
	var score := -INF
	for t: Vector4 in game.world.trees_near(open.x, open.z, 24.0):
		if t.z < 9.0 or t.z > 20.0:
			continue
		var worth := t.z * 0.15
		for other: Vector4 in game.world.trees_near(t.x, t.y, 9.0):
			worth -= 1.0 if other.z > 3.0 else 0.2
		if worth > score:
			score = worth
			best = {tree = t}
	var tree: Vector4 = best.tree
	var foot := over(Vector3(tree.x, 0, tree.y), 0.0)
	var down: Vector3 = game.world.normal(foot.x, foot.z) * Vector3(1, 0, 1)
	# It falls across the open ground, which the lens looks over.
	var inward := ((open - foot) * Vector3(1, 0, 1)).normalized()
	var side := inward
	var fall := (inward.cross(Vector3.UP) + inward * 0.35 + down).normalized()
	weather(foot, "fair", 10.5)
	player.gain("axe")
	player.take_tool(0)
	stand(foot - fall * 1.25 + side * 0.4)
	look_at_point(foot + Vector3(0, 1.3, 0))
	print("timber ", tree, " ", game.world.species(game.world.tree_species(int(tree.w))).name)
	# All but the last three blows are done.
	for k in 80:
		if game.woods._wounds.get(int(tree.w), 0.0) > 0.0 and game.woods._wounds[int(tree.w)] + 3.2 * _blow(tree) >= 1.0:
			break
		game.woods.strike(tree, player.position)
	var act := func() -> void:
		await wait(0.5)
		while game.woods.felled.is_empty() and _rolling and _clock < 7.0:
			player.stamina = 100.0
			player.swing()
			await wait(0.75)
	await roll("timber", 11.0, func(t: float) -> void:
		var back := ease_in_out((t - 1.6) / 2.6)
		var from := foot + side * lerpf(4.0, 8.2, back) - fall * lerpf(2.2, 0.5, back)
		film(over(from, lerpf(1.3, 1.6, back)), foot + fall * lerpf(0.0, 3.2, back) + Vector3(0, lerpf(1.2, 3.0, back), 0), lerpf(48.0, 66.0, back)), act)


func _blow(tree: Vector4) -> float:
	var d: float = game.woods.diameter(int(tree.w), tree.z)
	var wood: Dictionary = game.world.species(game.world.tree_species(int(tree.w)))
	return 1.0 / minf(maxf(3.0, 170.0 * d * d * wood.green / 900.0), 60.0)


func press(down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	Input.parse_input_event(event)


## Whether no rock rises within some meters.
func _bare(at: Vector3) -> bool:
	for thing: Dictionary in game.landscape.forest.things(at, 7.5):
		if thing.height > 0.35:
			return false
	return true


## The widest stream near the beach with a bank to stand on.
func fishing() -> void:
	var player: Player = game.player
	var shoals: Shoals = game.shoals
	var best := Vector3.INF
	for line: PackedVector4Array in shoals._lines:
		for p in line:
			var here := shoals.water(p.x, p.z)
			if not here.is_empty() and here.water == "stream" and here.depth > 0.3 and p.w > 3.0 and p.y > 1.5 and _bare(Vector3(p.x, p.y, p.z)) and game.world.trees_near(p.x, p.z, 7.0).size() < 3:
				if best == Vector3.INF or best.distance_to(game.crafting.home) > Vector3(p.x, p.y, p.z).distance_to(game.crafting.home):
					best = Vector3(p.x, p.y, p.z)
	for r: float in [3.5, 4.0, 5.0, 6.0]:
		for k in 24:
			var p := best + way(k * TAU / 24) * r
			var y: float = game.world.height(p.x, p.z)
			if y > best.y + 0.1 and y < best.y + 1.2 and shoals.water(p.x, p.z).is_empty() and player.position.distance_to(best) > 8.0:
				stand(p)
	weather(best, "fair", 8.2)
	player.gain("rod")
	player.take_tool(1)
	var stood := player.position
	var out := ((best - stood) * Vector3(1, 0, 1)).normalized()
	var side := out.cross(Vector3.UP)
	look_at_point(best)
	await wait(0.4)
	var angling: Angling = game.angling
	var act := func() -> void:
		player.swing()
		while angling.state != "wait":
			await get_tree().process_frame
		angling._kind = "salmon" if Fish.ALL.has("salmon") else angling._kind
		shoals.forget(angling._fish, true)
		angling._fish = shoals.lure(angling._kind, angling._at, player.time)
		while angling.state == "wait":
			angling._until = minf(angling._until, 2.4)
			await get_tree().process_frame
		await wait(0.7)
		player.swing()
		while angling.state == "fight":
			press(angling._pull < 0.6)
			angling._left -= 0.02
			await get_tree().process_frame
		press(false)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var hand := 1.0
	var least := 999
	for sign: float in [1.0, -1.0]:
		var blocked := 0
		for k in 10:
			for turn: float in [0.5, 0.75, 1.0]:
				var on := stood + (out * cos(turn) + side * sign * sin(turn)) * (0.8 + k * 0.42)
				blocked += int(game.landscape.forest.holds(Vector3(on.x, best.y + 0.9, on.z), 0.2)) + game.world.trees_near(on.x, on.z, 0.8).size()
		print("fishing side ", sign, " ", blocked)
		if blocked < least:
			least = blocked
			hand = sign
	await roll("fishing", 13.0, func(t: float) -> void:
		var turn := hand * lerpf(0.5, 0.95, t / 13.0)
		var from := stood + (out * cos(turn) + side * sin(turn)) * 3.7
		film(over(from, 0.0) * Vector3(1, 0, 1) + Vector3(0, best.y + 0.9, 0), stood + out * 0.9 + Vector3(0, 1.0, 0), 50.0), act)


func deer() -> void:
	var player: Player = game.player
	var l := glade(15.0)
	weather(l, "fair", 8.0)
	var sun: Vector3 = game.sky.sun_direction(45.0, game.sky.hours)
	var lit := Vector3(sun.x, 0, sun.z).normalized()
	var ahead := lit.rotated(Vector3.UP, 0.7)
	stand(l - ahead * 6.5)
	face(ahead)
	player.gain("spear")
	player.take_tool(2)
	player.tool = "spear"
	var herds: Herds = game.herds
	for one in herds.deer:
		one.node.queue_free()
	herds.deer.clear()
	for k in 5:
		var one := herds.add("red_deer", l + ahead * (3.0 + 2.2 * (k % 3)) + ahead.cross(Vector3.UP) * (k * 2.6 - 5.5), k == 1)
		one.yaw = yaw_of(ahead.cross(Vector3.UP)) + 0.5 * sin(k * 2.0)
		one.wait = 60.0
	var calm := func() -> void:
		for one in herds.deer:
			one.fear = 0.0
			one.mood = "graze" if one.at.x > l.x or _clock < 2.0 else "alert"
			one.wait = 60.0
	var side := ahead.cross(Vector3.UP)
	await roll("deer", 6.0, func(t: float) -> void:
		calm.call()
		film(over(l - ahead * 3.0 + side * lerpf(-1.2, 0.2, t / 6.0), 0.95), l + ahead * 5.0 + Vector3(0, 0.95, 0), 38.0))
	await roll("spear", 6.5, func(t: float) -> void:
		if t < 3.4:
			calm.call()
		film(over(player.position - ahead * 2.3 + side * lerpf(0.75, 1.05, t / 6.5), 1.55), l + ahead * 3.0 + Vector3(0, 1.0, 0), 42.0), func() -> void:
			await wait(3.2)
			var prey: Dictionary = herds.deer[2]
			var to: Vector3 = prey.at + Vector3(0, 0.95 * prey.node.scale.y, 0)
			var fly := player.position.distance_to(to) / 19.0
			look_at_point(to + Vector3(0, 4.9 * fly * fly - 1.2 * fly, 0))
			player.swing())


# ---- a roof ----

const HUT := [["floor", 0, 0, 0, 0], ["floor", 1, 0, 0, 0], ["floor", 0, 0, 1, 0], ["floor", 1, 0, 1, 0],
	["wall", 0, 0, 0, 0], ["window", 1, 0, 0, 0], ["wall", 0, 0, 0, 1], ["wattle", 0, 0, 1, 1], ["wall", 2, 0, 0, 1], ["window", 2, 0, 1, 1],
	["doorway", 0, 0, 2, 0], ["wall", 1, 0, 2, 0],
	["roof", 0, 2, 1, 0], ["roof", 1, 2, 1, 0], ["roof", 0, 2, 0, 2], ["roof", 1, 2, 0, 2]]
const GABLES := [["gable", 0, 2, 0, 1], ["gable", 0, 2, 1, 3], ["gable", 2, 2, 0, 1], ["gable", 2, 2, 1, 3]]


func raise(piece: Array) -> void:
	var building: Building = game.crafting.building
	building._add(building.houses[0], piece[0], Vector3i(piece[1], piece[2], piece[3]), piece[4])
	building._settle(building.houses[0])


## Begins a hut on level ground, its door toward `out`; returns the frame of the house.
func site(out: Vector3) -> Transform3D:
	var at := glade(12.0)
	var top := -INF
	for x: float in [-1.5, 0.0, 1.5, 3.5]:
		for z: float in [-1.5, 0.0, 1.5, 3.5]:
			var p := at + Basis(Vector3.UP, yaw_of(-out)) * Vector3(x, 0, z)
			top = maxf(top, game.world.height(p.x, p.z))
	at.y = top + 0.25
	var frame := Transform3D(Basis(Vector3.UP, yaw_of(-out)), at)
	game.crafting.building.houses.append({frame = frame, inverse = frame.affine_inverse(), pieces = {}, slots = {}, joined = {}})
	return frame


func lit_side(hour: float) -> Vector3:
	var sun: Vector3 = game.sky.sun_direction(45.0, hour)
	return Vector3(sun.x, 0, sun.z).normalized()


func hut() -> void:
	var player: Player = game.player
	var frame := site(lit_side(10.0).rotated(Vector3.UP, 0.4))
	weather(frame.origin, "fair", 10.0)
	stand(frame * Vector3(-2.6, 0, 3.6))
	face(frame.basis * Vector3(1, 0, -0.6))
	player.gain("axe")
	var middle := frame * Vector3(1.0, 1.4, 1.0)
	var act := func() -> void:
		await wait(0.3)
		for piece: Array in HUT + GABLES:
			raise(piece)
			game.landscape.sounds.chop()
			if not player.body.acting():
				player.body.act("chop")
			await wait(0.27)
	await roll("hut", 7.5, func(t: float) -> void:
		var turn := lerpf(-0.75, 0.45, ease_in_out(t / 7.5))
		film(over(middle + frame.basis * Vector3(sin(turn), 0, cos(turn)) * 9.5, 2.3), middle, 50.0), act)
	# Through the door.
	player.gain("axe", -1)
	stand(frame * Vector3(0.0, 0, 1.2))
	face(frame.basis * Vector3(0, 0, 1))
	var door: Dictionary = game.crafting.building.houses[0].pieces.values().filter(func(p: Dictionary) -> bool: return p.kind == "doorway")[0]
	await roll("door", 6.5, func(t: float) -> void:
		film(over(frame * Vector3(lerpf(1.6, 1.1, t / 6.5), 0, 8.2 - t * 0.12), 1.5), frame * Vector3(0.4, 1.3, 2.0), 42.0), func() -> void:
			await wait(0.6)
			game.crafting.building.turn_door(door)
			await wait(0.4)
			hold("forward")
			await wait(1.5)
			hold("forward", false))


func night_in() -> void:
	var frame := site(lit_side(10.0))
	for piece: Array in HUT + GABLES:
		raise(piece)
	weather(frame.origin, "rain", 20.4)
	# The hours that the change skips would burn the fires down.
	await wait(0.3)
	var crafting: Crafting = game.crafting
	crafting.put("hearth", frame * Vector3(1.55, 0.0, 0.0), frame.basis.get_euler().y)
	var bed := crafting.put("bed", frame * Vector3(-0.35, 0.0, 0.35), frame.basis.get_euler().y)
	crafting.put("torch_post", over(frame * Vector3(1.4, 0, 4.0), 0.0), 0.0)
	crafting.put("chest", frame * Vector3(1.6, 0.0, 2.4), frame.basis.get_euler().y + PI * 0.5)
	for piece: Dictionary in game.crafting.building.houses[0].pieces.values():
		if piece.kind == "doorway":
			game.crafting.building.turn_door(piece)
	stand(frame * Vector3(0.75, 0, 1.6))
	face(frame.basis * Vector3(0.6, 0, -1))
	await roll("rain", 6.0, func(t: float) -> void:
		film(over(frame * Vector3(4.6 - t * 0.1, 0, 9.0 - t * 0.2), 1.5), frame * Vector3(1.0, 1.5, 1.0), 45.0))
	stand(frame * Vector3(0.62, 0, 0.6))
	game.player.yaw = yaw_of(bed.node.global_position - game.player.position)
	await roll("bed", 6.0, func(t: float) -> void:
		film(frame * Vector3(0.95 - 0.05 * t, 1.45, 1.9 - 0.04 * t), frame * Vector3(0.0, 0.42, -0.1), 60.0), func() -> void:
			await wait(0.5)
			if crafting.has_method("lie_down"):
				crafting.call("lie_down", bed))


# ---- the light ----


## Where the light stands over the wood, seen from the beach.
func outlook() -> Vector3:
	var beacon: Beacon = game.beacon
	var home: Vector3 = game.crafting.home
	var best := home
	var score := -INF
	for k in 4000:
		var p := home + Vector3(cos(k * 2.4), 0, sin(k * 2.4)) * sqrt(k) * 12.0
		p.y = game.world.height(p.x, p.z)
		if p.y < 0.8 or p.y > 60.0 or not beacon.in_sight(p + Vector3(0, 1.6, 0), 8.0):
			continue
		var to := (beacon.position - p) * Vector3(1, 0, 1)
		var far := to.length()
		if far < 350.0 or far > 1300.0:
			continue
		var worth := -far * 0.002
		for step: float in [4.0, 9.0, 15.0, 25.0, 40.0]:
			var q := p + to.normalized() * step
			for t: Vector4 in game.world.trees_near(q.x, q.z, 3.0 + step * 0.3):
				worth -= t.z * 0.05
		if worth > score:
			score = worth
			best = p
	return best


func light() -> void:
	var beacon: Beacon = game.beacon
	var at := outlook()
	var to := ((beacon.position - at) * Vector3(1, 0, 1)).normalized()
	var side := to.cross(Vector3.UP)
	print("outlook ", at, " ", at.distance_to(beacon.position))
	stand(at)
	face(to)
	game.player.gain("torch")
	weather(at, "fair", 23.4)
	var lens := func(t: float) -> void:
		film(over(at - to * 3.4 - side * 0.9, 1.5 + t * 0.02), at + to * 30.0 + Vector3(0, 8.5, 0), 55.0)
	await roll("light", 9.0, lens)
	# The same picture while the night goes: the light goes with it.
	game.sky.hours = floorf(game.sky.hours / 24.0) * 24.0 + 27.9
	game.sky.settle(at)
	await roll("fade", 9.0, func(t: float) -> void:
		game.sky.speed = 0.0 if t <= 0.0 else 24.0
		lens.call(9.0))
	game.sky.speed = 0.0


func stones() -> void:
	var beacon: Beacon = game.beacon
	weather(beacon.position, "fair", 23.5)
	# From the side with the fewest trunks.
	var best := 0.0
	var score := INF
	for k in 48:
		var turned := way(k * TAU / 48)
		var worth := absf(game.world.height(beacon.position.x + turned.x * 8.0, beacon.position.z + turned.z * 8.0) - beacon.position.y) * 0.5
		for far: float in [4.0, 6.0, 8.0, 10.0]:
			var from := beacon.position + turned * far
			for t: Vector4 in game.world.trees_near(from.x, from.z, 2.2):
				worth += 1.0 + t.z * 0.1
		if worth < score:
			score = worth
			best = k * TAU / 48
	print("stones from ", best, " ", score)
	var from := way(best)
	stand(beacon.position + from * 5.4)
	face(-from)
	hold("forward")
	await roll("stones", 7.0, func(t: float) -> void:
		if t > 1.2:
			hold("forward", false)
		film(over(beacon.position + from * (8.6 - t * 0.2) + from.cross(Vector3.UP) * 1.1, 1.0), beacon.position + Vector3(0, 3.0, 0), 66.0))
	hold("forward", false)


# ---- the sea ----


func raft() -> void:
	var player: Player = game.player
	var out := seaward()
	var side := out.cross(Vector3.UP)
	weather(game.crafting.home, "fair", 10.0)
	var near := water()
	var edge := reach(game.crafting.home, out, 0.25)
	stand(edge)
	face(out)
	var boat: Array[Boat] = []
	var act := func() -> void:
		await wait(0.4)
		boat.append(game.crafting.launch("raft", species_named("Scots pine"), near + out * 1.5 + Vector3(0, 0.9 - near.y, 0), yaw_of(out)))
		game.landscape.sounds.step("water", 5.0)
		await wait(2.2)
		player.board(boat[0])
	await roll("raft", 9.0, func(t: float) -> void:
		film(over(near + side * 7.0 - out * lerpf(5.0, 2.5, t / 9.0), 1.9), near + out * 1.5 + Vector3(0, 1.3 - near.y, 0), 46.0), act)


func open_sea(kind: String, sky: String, hour: float, title: String, seconds: float, turn: float, lens: Callable) -> void:
	var at := _places._place("sea")
	var middle := Vector3(at.x, 0, at.y)
	weather(middle, sky, hour)
	var wind: Vector2 = game.sky.weather.at(at.x, at.y, game.sky.hours).wind
	var down := Vector3(wind.x, 0, wind.y).normalized()
	var boat := aboard(kind, middle, yaw_of(down.rotated(Vector3.UP, turn)), 1.0)
	await wait(6.0)
	await roll(title, seconds, func(t: float) -> void: lens.call(t, boat, way(boat.global_rotation.y)))


## Meters aside, ahead and over the water from the boat, and what is looked at ahead of it.
func beside(boat: Boat, ahead: Vector3, aside: float, along: float, tall: float, to := 0.0, angle := 48.0) -> void:
	var at := boat.global_position * Vector3(1, 0, 1)
	var eye := at + ahead * along + ahead.cross(Vector3.UP) * aside
	eye.y = maxf(game.landscape.sea_height(eye.x, eye.z, game.time) + 0.5, tall)
	film(eye, at + ahead * to + Vector3(0, 1.9, 0), angle)


func sailing() -> void:
	await open_sea("raft", "fair", 10.5, "sailing", 7.0, 0.2, func(t: float, boat: Boat, ahead: Vector3) -> void:
		beside(boat, ahead, -5.6 + t * 0.15, -4.6 + t * 0.2, 2.0, 1.5))


func gale() -> void:
	await open_sea("karve", "storm", 18.3, "gale", 9.0, 0.9, func(t: float, boat: Boat, ahead: Vector3) -> void:
		beside(boat, ahead, -6.4 + t * 0.15, -3.4 - t * 0.2, 2.5, 0.6, 58.0))
	var boat: Boat = game.player.boat
	await roll("gale_deck", 7.0, func(_t: float) -> void:
		var ahead := way(boat.global_rotation.y)
		beside(boat, ahead, 1.5, -6.0, 3.1, 4.0, 64.0))


func turning() -> void:
	var out := seaward()
	var side := out.cross(Vector3.UP)
	weather(game.crafting.home, "storm", 18.0)
	var at := reach(game.crafting.home, out, 1.0)
	stand(at)
	face(out)
	await roll("turning", 8.0, func(t: float) -> void:
		film(over(at - out * (3.4 - t * 0.1) + side * 1.0, 1.35), at + out * 20.0 + Vector3(0, 4.6, 0), 52.0))


## Deep water with high land some way to one side of the sky.
func coast(toward: Vector3) -> Vector3:
	var best := Vector3.INF
	var score := -INF
	for k in 6000:
		var p := Vector3(cos(k * 2.4), 0, sin(k * 2.4)) * sqrt(k) * 80.0
		if absf(p.z) > 3800.0 or absf(p.x) > 12000.0 or game.world.height(p.x, p.z) > -8.0:
			continue
		var worth := 0.0
		for far in range(200, 2600, 200):
			var y: float = game.world.height(p.x + toward.x * far, p.z + toward.z * far)
			if far < 700 and y > -2.0:
				worth -= 200.0
			worth = maxf(worth, y * 1000.0 / maxf(far, 900.0)) if worth >= 0.0 else worth
		if worth > score:
			score = worth
			best = p
	return best


func landfall() -> void:
	var sun: Vector3 = game.sky.sun_direction(45.0, 5.6)
	var toward := Vector3(sun.x, 0, sun.z).normalized().rotated(Vector3.UP, 0.25)
	var at := coast(toward)
	weather(at, "fair", 5.6)
	var boat := aboard("karve", at, yaw_of(toward), 1.0)
	await wait(4.0)
	await roll("landfall", 9.0, func(t: float) -> void:
		var ahead := way(boat.global_rotation.y)
		beside(boat, ahead, 2.3, -6.9 + t * 0.1, 3.1, 8.0, 56.0))


func away() -> void:
	var at := _places._place("sea")
	var middle := Vector3(at.x, 0, at.y)
	weather(middle, "fair", 18.7)
	var ahead := way(deg_to_rad(75.0))
	var boat := aboard("karve", middle, yaw_of(ahead), 1.0)
	await wait(4.0)
	var stay := boat.global_position
	await roll("away", 11.0, func(t: float) -> void:
		film(over(stay - ahead * 6.6 + ahead.cross(Vector3.UP) * 2.6, 2.9 + t * 0.1), boat.global_position + Vector3(0, 1.9, 0), 54.0))


func dugout() -> void:
	var best := Vector3.INF
	for k in 9000:
		var p := Vector3(cos(k * 2.4) * sqrt(k) * 70.0, 0, 5200.0 + fmod(k * 0.618, 1.0) * 2200.0)
		var deep: float = -game.world.height(p.x, p.z)
		if absf(p.x) < 12000.0 and deep > 1.6 and deep < 4.0 and game.world.height(p.x + 60.0, p.z) > 1.0 and game.world.height(p.x, p.z + 40.0) < -1.0 and game.world.height(p.x, p.z - 40.0) < -1.0:
			best = p
			break
	weather(best, "fair", 10.0)
	var boat := aboard("dugout", best, yaw_of(Vector3(0, 0, 1)), 0.0)
	hold("forward")
	await wait(3.0)
	await roll("dugout", 6.0, func(t: float) -> void:
		game.player.stamina = 100.0
		beside(boat, Vector3(0, 0, 1), 6.0, 5.0 - t * 0.6, 1.6, 0.0, 48.0))
	hold("forward", false)


func reef() -> void:
	var best := Vector3.INF
	for k in 9000:
		var p := Vector3(cos(k * 2.4) * sqrt(k) * 70.0, 0, 5200.0 + fmod(k * 0.618, 1.0) * 2200.0)
		var deep: float = -game.world.height(p.x, p.z)
		if absf(p.x) < 12000.0 and deep > 3.2 and deep < 5.0:
			best = p
			break
	game.playing = false
	game.player.visible = false
	weather(best, "fair", 12.0)
	var shoals: Shoals = game.shoals
	var home := shoals.water(best.x, best.z)
	for k in 26:
		var kind: String = ["snapper", "parrotfish", "snapper"][k % 3]
		shoals.add(kind, best + Vector3(sin(k * 1.9) * 1.8, -1.5 - 0.35 * fmod(k * 0.618, 1.0) * 4.0, -3.0 - fmod(k * 0.377, 1.0) * 4.0), home).yaw = 1.2 + 0.4 * sin(k)
	await roll("reef", 6.0, func(t: float) -> void:
		for one in shoals.fish:
			one.aim = one.at + way(1.35) * 3.0
			one.scared = 0.0
			shoals._swim(one, Vector3(0, 900, 0), 0.0, game.time, get_process_delta_time())
		film(best + Vector3(1.2 - t * 0.5, -2.0, 0.6), best + Vector3(-t * 0.5, -2.1, -4.0), 55.0))
	game.playing = true
	game.player.visible = true


# ---- far shores ----


func far(title: String, kind: String, hour: float, seconds := 5.0) -> void:
	var at := _places._place(kind)
	var here := over(Vector3(at.x, 0, at.y), 0.0)
	var ahead := way(-deg_to_rad(at.z))
	weather(here, "fair", hour)
	stand(here)
	face(ahead)
	hold("forward")
	await roll(title, seconds, func(_t: float) -> void:
		var man: Vector3 = game.player.position
		film(over(man - ahead * 4.2 + ahead.cross(Vector3.UP) * 1.1, 1.75), man + ahead * 8.0 + Vector3(0, 1.7, 0), 52.0))
	hold("forward", false)


func tundra() -> void:
	await far("tundra", "clearing 2", 10.0, 6.0)


func boreal() -> void:
	await far("boreal", "clearing 3", 9.0)


func savanna() -> void:
	await far("savanna", "clearing 8", 17.2)


func jungle() -> void:
	var at := _places._place("woods 10")
	var l := lane(Vector3(at.x, 0, at.y), 14.0, 8, [10])
	var along := way(l[1])
	weather(l[0], "fair", 11.5)
	stand(l[0])
	face(along)
	hold("forward")
	await roll("jungle", 5.0, func(_t: float) -> void:
		var man: Vector3 = game.player.position
		film(over(man - along * 3.4 + along.cross(Vector3.UP) * 0.3, 2.7), man + along * 4.0 + Vector3(0, 1.9, 0), 62.0))
	hold("forward", false)


func dry() -> void:
	await far("dry", "clearing 6", 16.5)
