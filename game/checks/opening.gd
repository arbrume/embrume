## The waking on the beach, what the castaway says, the music and the light over the hill.
##
## Run with `-- --new --script=res://checks/opening.gd`; `--pictures=FOLDER` shows them.
extends "res://checks/play.gd"


func _init() -> void:
	called = "opening"
	parts = ["moods", "waking", "light", "stones", "music", "remembered"]


func moods() -> void:
	var calm := {aboard = false, wind = 5.0, rain = 0.0, fog = 0.0, day = 1.0, hour = 12.0, light = false, landfall = false}
	for c: Array in [
		[{}, "island"], [{day = 0.0}, ""], [{day = 0.0, light = true}, "beacon"], [{wind = 16.0}, "storm"], [{rain = 9.0}, "storm"],
		[{aboard = true}, "sail"], [{aboard = true, wind = 16.0}, "sail_heavy"], [{aboard = true, wind = 11.0}, "sail_rising"],
		[{aboard = true, wind = 1.0}, "sail_becalmed"], [{aboard = true, fog = 0.8}, "sail_fog"], [{aboard = true, day = 0.0, hour = 0.0}, "sail_night"],
		[{aboard = true, hour = 6.0}, "sail_dawn"], [{aboard = true, hour = 19.0}, "sail_evening"], [{aboard = true, landfall = true}, "sail_land"],
	]:
		var here := calm.duplicate()
		here.merge(c[0], true)
		var mood := Music.mood_of(here)
		check(mood == c[1], "%s: %s" % [c[0], mood if mood != "" else "silence"])
	check(not Music.breaks("waking", "sail") and not Music.breaks("sail", "sail_evening") and Music.breaks("sail", "island") and Music.breaks("island", "storm"), "only danger, land and boats cut a piece short")


func waking() -> void:
	var player: Player = game.player
	var spoken: Array[String] = []
	var ended := [false]
	(func() -> void:
		await game._wake()
		ended[0] = true).call()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	check(_only_shadow() and not game.hud._gauges.health.is_visible_in_tree(), "neither the body nor the gauges show, only a shadow")
	for moment: float in [1.5, 7.8, 11.0, 15.5]:
		while is_instance_valid(game._waking) and game._waking._time < moment:
			await get_tree().process_frame
			if game.hud._speech.text != "" and not game.hud._speech.text in spoken:
				spoken.append(game.hud._speech.text)
		get_tree().paused = true
		if moment < 2.0:
			await _over_the_lids()
		await picture("waking-%d" % moment)
		get_tree().paused = false
	while not ended[0]:
		await get_tree().process_frame
	game.playing = true
	check(player.visible and game.hud._gauges.health.is_visible_in_tree(), "on the feet, with body and gauges")
	for k in 200:
		await wait(0.2)
		if game.hud._speech.text != "" and not game.hud._speech.text in spoken:
			spoken.append(game.hud._speech.text)
		if spoken.size() >= 4 and not game.thoughts.speaking():
			break
	check(spoken == Array(Thoughts.WAKING.map(func(k: String) -> String: return Thoughts.LINES[k]), TYPE_STRING, "", null), "said %d lines in turn" % spoken.size())
	# A second waking ends at a key.
	game._wake()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await wait(0.8)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_SPACE
	key.pressed = true
	Input.parse_input_event(key)
	await wait(0.3)
	check(game._waking == null and player.visible, "a key ends it")
	game.playing = true


## With the eyes shut, the picture is black but for the first words.
func _over_the_lids() -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var words: Rect2 = game.get_viewport().get_screen_transform() * game.hud._speech.get_global_rect().grow(6.0)
	var lit := [0, 0]
	for y in range(0, image.get_height(), 2):
		for x in range(0, image.get_width(), 2):
			if image.get_pixel(x, y).get_luminance() > 0.1:
				lit[int(words.has_point(Vector2(x, y)))] += 1
	check(game.hud._speech.text == Thoughts.LINES.sand and lit[1] > 100 and lit[0] == 0, "eyes shut: %d bright points in the words, %d elsewhere" % [lit[1], lit[0]])


## Waits until something was said, for some seconds at most.
func _hears(key: String, seconds: float) -> bool:
	while seconds > 0.0 and not key in game.thoughts.said:
		await wait(0.1)
		seconds -= 0.1
	return key in game.thoughts.said


func _only_shadow() -> bool:
	return game.player.body._meshes.all(func(m: MeshInstance3D) -> bool: return m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)


func hour(at: float) -> void:
	game.sky.hours = at
	game.sky.settle(game.player.position)
	await wait(0.3)


func light() -> void:
	var beacon: Beacon = game.beacon
	var player: Player = game.player
	game.sky.speed = 0.0
	game.menu.values.third = false
	stand(game.crafting.home)
	check(game.landscape.footing(player.position) == "sand", "the castaway wakes on sand, at %s" % player.position)
	check(game._floats(player.position), "water for a boat lies close by")
	var away := Vector2(beacon.position.x - player.position.x, beacon.position.z - player.position.z).length()
	print("      the light stands at %s, %.0f m from the beach" % [beacon.position, away])
	var cells := beacon.island(game.crafting.home)
	var seen := 0
	for cell in cells:
		var x := cell.x * Beacon.CELL
		var z := cell.y * Beacon.CELL
		seen += int(beacon.in_sight(Vector3(x, game.world.height(x, z) + Player.EYES, z)))
	check(seen > cells.size() * 0.9, "the ground hides it from %d of %d places on the island" % [cells.size() - seen, cells.size()])
	await hour(12.0)
	check(beacon.shine == 0.0, "no light at noon")
	look_at_point(beacon.position + Vector3(0, 120, 0))
	await wait(2.0)
	check(not "light" in game.thoughts.said, "nothing said of it by day")
	await picture("noon")
	await hour(23.5)
	look_at_point(beacon.position + Vector3(0, 120, 0))
	check(beacon.shine > 0.99, "full light before midnight")
	await wait(3.0)
	await picture("night")
	print("      fog %.2f, rain %.1f, cover %.2f" % [game.sky.here.fog, game.sky.here.rain, game.sky.here.cover])
	check(await _hears("light", 12.0) or game.sky.here.fog > 0.5, "the castaway remarks on it")
	# From the sea, one to four kilometers off.
	for k in 400:
		var out := beacon.position + Vector3(cos(k * 2.4), 0, sin(k * 2.4)) * (1000.0 + k * 7.5)
		if game.world.height(out.x, out.z) < -3.0 and beacon.in_sight(Vector3(out.x, 1.0, out.z), 20.0):
			game.player.position = Vector3(out.x, -1.0, out.z)
			print("      seen from the sea at %.0f m" % (1000.0 + k * 7.5))
			break
	look_at_point(beacon.position + Vector3(0, 300, 0))
	await wait(1.0)
	await picture("night-from-afar")
	await hour(33.0)
	stand(game.crafting.home)
	look_at_point(beacon.position + Vector3(0, 60, 0))
	check(await _hears("hill", 20.0), "and in the morning on the hill")


func stones() -> void:
	var beacon: Beacon = game.beacon
	stand(beacon.position + Vector3(9, 0, 9))
	look_at_point(beacon.position + Vector3(0, 1.5, 0))
	await wait(1.0)
	await picture("stones-by-day")
	await hour(47.5)
	look_at_point(beacon.position + Vector3(0, 4, 0))
	await wait(1.0)
	await picture("stones-by-night")
	var stone: Vector3 = beacon._stones[0]
	var pushed := beacon.push_out(stone + Vector3(0.1, 0, 0))
	check(Vector2(pushed.x - stone.x, pushed.z - stone.z).length() > 0.79, "the stones stop a walker")


func music() -> void:
	var music: Music = game.music
	if not DirAccess.dir_exists_absolute(game.data + "/music"):
		print("      no music in the data")
		return
	for mood: String in Music.PIECES:
		for piece: String in Music.PIECES[mood]:
			var stream := AudioStreamMP3.load_from_file("%s/music/%s.mp3" % [game.data, piece])
			check(stream != null and stream.get_length() > 60.0, "%s lasts %.0f s" % [piece, stream.get_length() if stream else 0.0])
	for who: String in Character.PEOPLE:
		for key: String in Thoughts.LINES:
			var stream := AudioStreamMP3.load_from_file("%s/voices/%s/%s.mp3" % [game.data, who, key])
			check(stream != null and stream.get_length() > 1.0, "the %s says %s in %.1f s" % [who, key, stream.get_length() if stream else 0.0])
	game.set_process(false)
	var here := {aboard = false, wind = 5.0, rain = 0.0, fog = 0.0, day = 1.0, hour = 12.0, light = false, landfall = false}
	music.begin("island")
	here.aboard = true
	for k in 40:
		music.advance(0.5, here)
	check(music.mood == "sail", "a boat brings its own piece: %s" % music.playing)
	here.wind = 16.0
	for k in 40:
		music.advance(0.5, here)
	check(music.mood == "sail_heavy", "a gale cuts it short: %s" % music.playing)
	game.set_process(true)


func remembered() -> void:
	var thoughts: Thoughts = game.thoughts
	thoughts.waiting.clear()
	var said: Array = thoughts.said.duplicate()
	Saving.write(game)
	thoughts.said.clear()
	Saving.read(game)
	check(not said.is_empty() and game.thoughts.said == said, "a saved game knows what was said: %s" % [said])
	check(thoughts.waiting.is_empty(), "and has nothing more to say")
	# Saved while the first lines were still to come.
	thoughts.said.assign(["sand"])
	thoughts.waiting.assign(["how", "hello", "plan"])
	Saving.write(game)
	thoughts.said.clear()
	thoughts.waiting.clear()
	Saving.read(game)
	check(thoughts.said == ["sand"] and thoughts.waiting == ["how", "hello", "plan"], "a game left early goes on with %s, after %s" % [thoughts.waiting, thoughts.said])
	thoughts.say("how")
	thoughts.say("sand")
	check(thoughts.waiting.size() == 3, "nothing is said twice")
	var state: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Saving.path))
	state.erase("said")
	state.erase("waiting")
	var file := FileAccess.open(Saving.path, FileAccess.WRITE)
	file.store_string(JSON.stringify(state))
	file.close()
	Saving.read(game)
	check(thoughts.said == Thoughts.WAKING and thoughts.waiting.is_empty(), "a game from before the voice has all of it behind it")
