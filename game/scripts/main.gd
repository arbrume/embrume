## Starts the game: loads the world, then runs the sky, the landscape and the player.
##
## Options after `--`: `--world=FOLDER`, `--data=FOLDER`, `--new` to ignore the saved game,
## `--who=man` or `--who=woman` to pick the castaway, `--live` for the debug mode,
## `--test` for the test mode, and `--chapter=KEY` to begin in it with one of `Chapters`,
## `--waking` to begin a check with the castaway waking up,
## `--script=res://FILE.gd` to run a script of `checks/`, which gets this node.
extends Node3D

## Set by a restart: the scene loads again, and begins a new game.
static var restarted := false

var data := "C:/embrume/data-4"
var folder := "C:/embrume/worlds/w21s"
var world := EmbrumeWorld.new()
var sky := Sky3D.new()
var landscape := Landscape.new()
var camera := Camera3D.new()
var woods := Woodcutting.new()
var gathering := Gathering.new()
var crafting := Crafting.new()
var player := Player.new()
var hud := Hud.new()
var menu := Menu.new()
var rain := Rain.new()
var builder := Builder.new()
var shoals := Shoals.new()
var angling := Angling.new()
var herds := Herds.new()
var bears := Bears.new()
var hunters: Array[Hunters] = [Wolves.new(), SabreCats.new(), Mammoths.new()]
var tutorial := Tutorial.new()
var beacon := Beacon.new()
var music := Music.new()
var thoughts := Thoughts.new()
var crossing := Crossing.new()
var fallen := Fallen.new()
var storm := Storm.new()
var stations := Stations.new()
var trial: Trial
## The debug mode, with `--live`.
var live: Live
var time := 0.0
var playing := false
var ready_to_run := false
var _fresh := false
var _check := ""
var _who := ""
## Whether the command line named the castaway.
var _asked := false
var _choice: Choice
var _waking: Waking
var _resting: Resting
var _beach := Vector3.ZERO
## The hour of the game while the choice shows its morning.
var _hours := 0.0
var _live := false
## Whether the game begins with the castaway waking up.
var _wakes := false
## Where the game that this one takes over from looks.
var _resume := ""


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.split("=", true, 1)
		match parts[0]:
			"--world": folder = parts[1]
			"--data": data = parts[1]
			"--new": _fresh = true
			"--who": _who = parts[1]
			"--live": _live = true
			"--test": Trial.on = true
			"--chapter":
				if not restarted:
					Trial.chapter = parts[1]
			"--waking": _wakes = true
			"--resume": _resume = parts[1]
			"--script": _check = parts[1]
	_asked = _who != "" and not restarted
	if Trial.on:
		Saving.path = Trial.SAVE
		if Trial.chapter != "" and not Chapters.ALL.has(Trial.chapter):
			printerr("no chapter is called %s: there are %s" % [Trial.chapter, ", ".join(Chapters.ALL.keys())])
			Trial.chapter = ""
		if _who == "" or restarted:
			_who = Trial.who
	if _resume != "" and not restarted:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MINIMIZED)
	_bind_keys()
	if not world.open(folder):
		get_tree().quit(1)
		return
	if not get_tree().node_added.is_connected(Horizon.give_room):
		get_tree().node_added.connect(Horizon.give_room)
	add_child(sky)
	sky.setup(world.seed())
	add_child(landscape)
	if not landscape.setup(world, data):
		get_tree().quit(1)
		return
	camera.far = 40000.0
	camera.near = 0.1
	camera.fov = 65.0
	# The eye gets used to the shade of the woods and to the glare of the sea.
	var eye := CameraAttributesPractical.new()
	eye.auto_exposure_enabled = true
	eye.auto_exposure_scale = 0.19
	eye.auto_exposure_speed = 8.0
	get_tree().create_timer(3.0).timeout.connect(eye.set.bind("auto_exposure_speed", 1.2))
	eye.auto_exposure_min_sensitivity = 10.0
	eye.auto_exposure_max_sensitivity = 155.0
	camera.attributes = eye
	add_child(camera)
	camera.make_current()
	add_child(rain)
	ready_to_run = true
	_start_game()


func _bind_keys() -> void:
	var keys := {
		forward = KEY_W, back = KEY_S, left = KEY_A, right = KEY_D, jump = KEY_SPACE, run = KEY_SHIFT, use = KEY_E,
		hoist = KEY_R, lower = KEY_F, bag = KEY_TAB, map = KEY_M, save = KEY_F5, faster = KEY_T,
		view = KEY_V, build = KEY_B, remove = KEY_X, skip = KEY_N, dodge = KEY_Q, mend = KEY_G, anchor = KEY_C,
	}
	for action: String in keys:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		var event := InputEventKey.new()
		# The place of the key, so that every keyboard layout works.
		event.physical_keycode = keys[action]
		InputMap.action_add_event(action, event)


func _start_game() -> void:
	var taken := {}
	if _resume != "" and not restarted:
		var eye := _resume.split_floats(",")
		taken = await Live.take_over(self, Vector3(eye[0], eye[1], eye[2]))
		if taken.is_empty():
			return
	add_child(woods)
	woods.setup(landscape)
	add_child(gathering)
	gathering.setup(landscape)
	add_child(crafting)
	add_child(player)
	crafting.player = player
	crafting.landscape = landscape
	crafting.sky = sky
	crafting.woods = woods
	crafting.setup()
	player.woods = woods
	player.gathering = gathering
	player.crafting = crafting
	player.angling = angling
	player.herds = herds
	player.setup(landscape, sky, camera)
	add_child(crossing)
	crossing.setup(player)
	add_child(fallen)
	fallen.setup(landscape, crafting.building)
	player.fallen = fallen
	hud.fallen = fallen
	add_child(storm)
	storm.setup(landscape, sky, crafting, player)
	player.storm = storm
	crafting.storm = storm
	add_child(stations)
	stations.setup(landscape, sky, _sites())
	stations.said.connect(hud.say)
	for one: Object in [player, crafting, hud]:
		one.stations = stations
	add_child(shoals)
	shoals.setup(landscape)
	add_child(angling)
	angling.setup(player, shoals, landscape, sky)
	add_child(herds)
	herds.setup(landscape, sky, player)
	add_child(builder)
	builder.setup(player, crafting, landscape)
	hud.builder = builder
	add_child(hud)
	hud.setup(player, sky, landscape, crafting)
	for source: Node in [angling, herds, builder, fallen, storm]:
		source.said.connect(hud.say)
	add_child(tutorial)
	tutorial.setup(self)
	add_child(music)
	music.setup(data + "/music")
	add_child(thoughts)
	thoughts.setup(self)
	add_child(menu)
	menu.setup(landscape)
	menu.save_asked.connect(_save)
	menu.quit_asked.connect(func() -> void:
		_save()
		get_tree().quit())
	menu.choice_asked.connect(func() -> void:
		menu.open(false)
		_choose())
	menu.restart_asked.connect(_restart)
	menu.lessons_asked.connect(func() -> void:
		menu.open(false)
		if tutorial.step < 0:
			tutorial.start()
		else:
			tutorial.stop())
	woods.fell_down.connect(func(at: Vector3, mass: float) -> void:
		bears.noise(at, 110.0)
		landscape.sounds.crash(clampf(mass / 900.0 - 8.0, -14.0, 2.0) - at.distance_to(player.position) * 0.12))
	_beach = first_beach()
	add_child(beacon)
	beacon.setup(world, _beach)
	player.beacon = beacon
	landscape.cave.setup(landscape, beacon.position, _beach)
	landscape.cave.said.connect(hud.say)
	landscape.cave.populate(player)
	add_child(bears)
	bears.setup(landscape, sky, player, crafting, herds, _beach)
	bears.said.connect(hud.say)
	player.bears = bears
	for pack in hunters:
		add_child(pack)
		pack.setup(landscape, sky, player, bears, _beach)
	crafting.resting.connect(_rest)
	crafting.home = _beach
	crafting.beach = _beach
	player.position = crafting.home
	player.yaw = PI
	if not taken.is_empty():
		Live.restore(self, taken)
		_who = ""
		hud.say("The new build goes on.")
	elif Trial.on and Trial.chapter != "":
		_wakes = Trial.chapter == "waking"
		player.become(_who)
		Chapters.begin(self, Trial.chapter)
		hud.say(Chapters.ALL[Trial.chapter].name + ".")
	elif _fresh or restarted or not Saving.read(self):
		_wakes = _wakes or _check == "" and not Trial.on
	elif Trial.on and player.body and not _asked:
		_who = player.body.who
	sky.settle(player.position)
	landscape.sea.blow(sky.weather_at(player.position.x, player.position.z, sky.hours).wind, 4000.0)
	if _live:
		live = Live.new()
		add_child(live)
		live.setup(self)
	if Trial.on:
		trial = Trial.new()
		add_child(trial)
		trial.setup(self)
	if _check != "" and player.body == null and _who == "":
		_who = "man"
	if _who in Character.PEOPLE:
		player.become(_who)
	if player.body == null:
		_choose()
		return
	if _wakes:
		await _wake()
	playing = true
	var begins := Trial.chapter
	Trial.chapter = ""
	if _check == "":
		menu.open(taken.get("paused", false))
		if Trial.on and begins == "" and taken.is_empty():
			trial.welcome()
	else:
		var source: GDScript = load(_check)
		if source == null or not source.can_instantiate():
			get_tree().quit(1)
			return
		var script: Node = source.new()
		add_child(script)
		script.run(self)


## The special places that the generator wrote for this world, if any.
func _sites() -> Array:
	var state: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder + "/world.json"))
	return state.get("sites", []) if state is Dictionary else []


## Lets the castaway come to on the beach.
func _wake() -> void:
	_wakes = false
	playing = false
	hud.gauges(false)
	hud.visible = true
	player.put_away()
	# Only the shadow of the body, as when one looks through its eyes.
	player.body.seen(false)
	player.body.armed("")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_waking = Waking.new()
	add_child(_waking)
	_waking.setup(camera, player.position, player.yaw, player.body)
	music.begin("waking")
	for key in Thoughts.WAKING:
		thoughts.say(key)
	await _waking.up
	_waking.queue_free()
	_waking = null
	player.visible = true
	hud.gauges(true)


## Shows the castaway in bed, then lets the night pass behind closed eyes.
func _rest(bed: Dictionary) -> void:
	if _resting:
		return
	hud.open_bag(false)
	_resting = Resting.new()
	add_child(_resting)
	_resting.setup(player, bed.node.global_transform)
	await _resting.asleep
	crafting.sleep()
	await _resting.up
	_resting.queue_free()
	_resting = null


## Asks which of the two to play, on the first beach and by the light of the morning.
func _choose() -> void:
	playing = false
	_hours = sky.hours
	var moment := time
	var speed := sky.speed
	# A game already begun is held, the day with it.
	if player.body:
		sky.speed = 0.0
	var pace := crafting.boats.map(func(b: Boat) -> Array: return [b.linear_velocity, b.angular_velocity])
	for boat in crafting.boats:
		boat.process_mode = Node.PROCESS_MODE_DISABLED
	hud.visible = false
	player.visible = false
	player.put_away()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	sky.hours = floorf(_hours / 24.0) * 24.0 + 9.0
	sky.settle(_beach)
	_choice = Choice.new()
	add_child(_choice)
	_choice.setup(landscape, _beach, sky.sun_direction(world.latitude(_beach.z).x, sky.hours), camera, player.body == null)
	var who: String = await _choice.chosen
	if _choice.lessons:
		tutorial.start()
	_choice.queue_free()
	_choice = null
	player.become(who)
	sky.speed = speed
	sky.hours = _hours
	sky.settle(player.position)
	# The boats waited: the waves come back to where they left them.
	time = moment
	for k in pace.size():
		var boat := crafting.boats[k]
		boat.process_mode = Node.PROCESS_MODE_INHERIT
		boat.linear_velocity = pace[k][0]
		boat.angular_velocity = pace[k][1]
	hud.visible = true
	player.visible = true
	if _wakes:
		await _wake()
	playing = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## The beach that the world names, or else a low sandy shore in the south of the temperate island,
## whose hill hides the ice.
func first_beach() -> Vector3:
	var told: Variant = world.start()
	if told != null:
		return told
	var random := RandomNumberGenerator.new()
	random.seed = world.seed()
	var best := Vector3(0, -INF, 0)
	var score := -INF
	for k in 60000:
		var at := Vector2(random.randf_range(-2700, 500), random.randf_range(-4300, -2950))
		var y := world.height(at.x, at.y)
		if y < 1.2 or y > 2.2:
			continue
		var flat := world.normal(at.x, at.y).y
		var ground := world.ground(at.x, at.y)
		var worth := flat * 30.0 + minf(ground.y, 0.6) - (0.0 if landscape.footing(Vector3(at.x, y, at.y)) == "sand" else 4.0)
		# Water deep enough for a boat close by.
		for a in 8:
			var d := -world.height(at.x + cos(a * PI / 4) * 32.0, at.y + sin(a * PI / 4) * 32.0)
			if d > 1.0 and d < 6.0:
				worth += 0.25
		if worth > score:
			score = worth
			best = Vector3(at.x, y, at.y)
	return _sand_near(best)


## The nearest level sand with water for a boat close by, or the place itself where there is none.
func _sand_near(from: Vector3) -> Vector3:
	for k in 40000:
		var at := from + Vector3(cos(k * 2.4), 0, sin(k * 2.4)) * sqrt(k) * 3.0
		at.y = world.height(at.x, at.z)
		if (at.y > 1.2 and at.y < 2.0 and world.normal(at.x, at.z).y > 0.985 and _floats(at) and _all_sand(at)
				and world.trees_near(at.x, at.z, 6.0).is_empty()):
			return at
	return from


func _floats(at: Vector3) -> bool:
	return range(8).any(func(a: int) -> bool: return world.height(at.x + cos(a * PI / 4) * 32.0, at.z + sin(a * PI / 4) * 32.0) < -1.0)


func _all_sand(at: Vector3) -> bool:
	for j in 6:
		var beside := at + Vector3(cos(j * PI / 3), 0, sin(j * PI / 3)) * 4.0
		beside.y = world.height(beside.x, beside.z)
		if landscape.footing(beside) != "sand":
			return false
	return true


func _unhandled_input(event: InputEvent) -> void:
	if _choice and event.is_action_pressed("ui_cancel"):
		# Keeps the present castaway; before there is one, leaves the game.
		if player.body:
			_choice.chosen.emit(player.body.who)
		else:
			get_tree().quit()
		return
	if not playing or _resting:
		return
	if builder.active and not hud.bag_open and not hud.map_open and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and builder.handle(event):
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		player.look(event.relative * menu.values.mouse)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if hud.bag_open:
			return
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		else:
			player.swing()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		player.fighting.raise(event.pressed and not hud.bag_open and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED)
	elif event.is_action_pressed("mend"):
		var mend := Mending.offer(player)
		if mend.has("act"):
			mend.act.call()
	elif event.is_action_pressed("anchor"):
		Seaworthy.turn_anchor(player)
	elif event.is_action_pressed("dodge"):
		player.fighting.dodge()
	elif event.is_action_pressed("use"):
		var offer := player.offer()
		if offer.has("act"):
			offer.act.call()
	elif event.is_action_pressed("bag"):
		hud.open_bag(not hud.bag_open)
	elif event.is_action_pressed("build"):
		if player.boat or player.swimming:
			hud.say("Not from the water.")
		else:
			hud.open_bag(false)
			builder.open(not builder.active)
			angling.reel_in()
	elif event.is_action_pressed("skip"):
		tutorial.skip()
	elif event is InputEventKey and event.pressed and event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_3:
		player.take_tool(event.physical_keycode - KEY_1)
	elif event is InputEventKey and event.pressed and event.physical_keycode == KEY_4:
		player.fighting.bandage()
	elif event.is_action_pressed("map"):
		hud.open_map(not hud.map_open)
	elif event.is_action_pressed("save"):
		_save()
	elif event.is_action_pressed("view"):
		menu.change_view()
	elif event.is_action_pressed("faster"):
		sky.speed = 20.0 if sky.speed < 2.0 else 1.0
	elif event.is_action_pressed("ui_cancel"):
		if hud.bag_open or hud.map_open:
			hud.open_bag(false)
			hud.open_map(false)
		elif builder.active:
			builder.open(false)
		else:
			get_viewport().set_input_as_handled()
			menu.open(true)


func _save() -> void:
	hud.say("Saved." if Saving.write(self) else "The game could not be saved.")


## Sets the game aside in a file of its own and begins a new one.
func _restart() -> void:
	if not Saving.set_aside(self):
		menu.open(false)
		hud.say("The game could not be saved, so it goes on.")
		return
	restarted = true
	Trial.who = player.body.who
	get_tree().paused = false
	get_tree().reload_current_scene()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and player.body != null and _check == "":
		if _choice:
			sky.hours = _hours
		Saving.write(self)


func _process(delta: float) -> void:
	if not ready_to_run:
		return
	delta = minf(delta, 0.1)
	time += delta
	if playing:
		crossing.advance()
		player.busy = hud.bag_open or _resting != null
		player.third = menu.values.third
		player.time = time
		player.advance(delta)
		gathering.follow(player.position)
		crafting.advance()
		fallen.advance(sky.hours, time, delta)
		storm.advance(delta)
		stations.advance(player.position, delta)
		builder.follow()
		shoals.follow(player.head(), player.position, Vector2(player.velocity.x, player.velocity.z).length(), time, delta)
		herds.follow(player.position, delta)
		bears.follow(delta)
		for pack in hunters:
			pack.follow(delta)
		tutorial.follow()
		thoughts.notice(delta)
		for boat in crafting.boats:
			boat.time = time
	var eye := camera.global_position
	var depth := landscape.depth(eye.x, eye.z)
	var surface := landscape.sea_height(eye.x, eye.z, time) if depth > 0.0 else -INF
	sky.under_water = eye.y < surface
	sky.advance(delta, eye, world, time)
	if _choice == null or player.body == null:
		# While this game waits to take over from another, there is no storm yet.
		var wind := storm.sea_wind() if storm.sky else sky.wind
		landscape.sea.blow(wind, delta * maxf(sky.speed, 1.0))
	landscape.follow(camera, time)
	landscape.dry(crafting.boats, eye)
	beacon.advance(sky)
	if playing or _waking:
		_accompany(delta)
	landscape.cave.advance(delta, eye, sky)
	rain.follow(eye, sky, playing and _covered())
	if playing:
		hud.advance(delta)
	landscape.listen(delta, eye, sky)


## Whether no rain falls about the castaway; in the mouth of the cave it still shows.
func _covered() -> bool:
	var at := player.position
	return landscape.cave.daylight(at) < Cave.DARK if landscape.cave.holds(at) else crafting.sheltered(at)


## The voice of the castaway, and the music for the place and the weather.
func _accompany(delta: float) -> void:
	thoughts.advance(delta)
	music.hushed = thoughts.speaking()
	music.advance(delta, {
		aboard = player.boat != null, wind = sky.wind.length(), rain = sky.here.rain, fog = sky.here.fog, day = sky.day_light(),
		hour = fposmod(sky.hours, 24.0), light = thoughts.beacon_in_view(), landfall = music.landfall(player.boat, world, delta), fight = landscape.cave.fighting(),
	})


## Waits until everything in sight is loaded, then writes the picture.
func picture(file: String) -> void:
	var eye := camera.global_position
	sky.settle(eye)
	landscape.sea.blow(sky.weather.at(eye.x, eye.z, sky.hours).wind, 4000.0)
	for k in 20:
		await get_tree().process_frame
	while not landscape.forest.settled():
		await get_tree().process_frame
	var start := Time.get_ticks_usec()
	for k in 90:
		await get_tree().process_frame
	var each := (Time.get_ticks_usec() - start) / 90000.0
	get_viewport().get_texture().get_image().save_png(file)
	var tris := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000000.0
	print("%s: %.1f ms a frame, %.1f M triangles, %s, %s" % [file, each, tris, landscape.forest.statistics(), sky.here])
