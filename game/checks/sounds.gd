## Walks on every kind of ground, counts and records what is heard: `--script=res://checks/sounds.gd`,
## with `--record=FOLDER` to keep the recordings.
extends Node

var failures := 0


func expect(what: String, good: bool, seen: Variant = "") -> void:
	print("%s %s %s" % ["ok   " if good else "FAIL ", what, seen])
	failures += int(not good)


func run(main: Node) -> void:
	var folder := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--record="):
			folder = argument.trim_prefix("--record=")
	Saving.path = "user://check-%d.json" % OS.get_process_id()
	var player: Player = main.player
	var sounds: Sounds = main.landscape.sounds
	while not main.landscape.forest.settled():
		await get_tree().process_frame
	for sheet: String in sounds.takes:
		var sizes := {}
		for take: AudioStreamWAV in sounds.takes[sheet]:
			sizes[hash(take.data)] = true
		expect("%s: takes that differ" % sheet, sizes.size() == sounds.takes[sheet].size() and sizes.size() > 1, sizes.size())
	var order := range(48).map(func(_k: int) -> int: return hash(sounds._draw("step_litter").data))
	expect("no take twice in a row", range(47).all(func(k: int) -> bool: return order[k] != order[k + 1]))
	var steps := [0]
	var moments := {}
	var both := [0]
	player.body.stepped.connect(func(_pace: float) -> void:
		steps[0] += 1
		both[0] += int(moments.has(Engine.get_process_frames()))
		moments[Engine.get_process_frames()] = true)
	var record := AudioEffectRecord.new()
	AudioServer.add_bus_effect(0, record)
	var found := {}
	var random := RandomNumberGenerator.new()
	random.seed = 3
	for k in 60000:
		var at := Vector3(random.randf_range(-12900, 12900), 0, random.randf_range(-7000, 7000))
		if main.world.height(at.x, at.z) > 0.4:
			var ground: String = main.landscape.footing(at)
			# Uphill a stride is shorter.
			var level: bool = ground == "stone" or absf(main.world.height(at.x, at.z - 6.0) - main.world.height(at.x, at.z)) < 1.5
			if not found.has(ground) and level and main.landscape.footing(at + Vector3(0, 0, -6)) == ground:
				found[ground] = at
	print("sounds: grounds found ", found.keys())
	# In calm air, for a storm slows the walk.
	main.sky.forced = {wind = Vector2.ZERO}
	for ground: String in found:
		var at: Vector3 = found[ground]
		at.y = main.world.height(at.x, at.z)
		player.position = at
		player.velocity = Vector3.ZERO
		player.yaw = 0.0
		await get_tree().create_timer(0.8).timeout
		steps[0] = 0
		var from := player.position
		record.set_recording_active(true)
		Input.action_press("forward")
		await get_tree().create_timer(4.0).timeout
		Input.action_release("forward")
		record.set_recording_active(false)
		var wave := record.get_recording()
		var way := Vector2(player.position.x - from.x, player.position.z - from.z).length()
		var level := 0.0
		for n in range(0, wave.data.size() - 1, 64):
			level = maxf(level, absf(wave.data.decode_s16(n) / 32768.0))
		var stride: float = way / maxf(steps[0], 1)
		if ground != "stone" and ground != "water" and ground != "gravel":
			expect("%s: a stride of a walker" % ground, stride > 0.45 and stride < 1.2, "%.2f m, %d steps, peak %.2f" % [stride, steps[0], level])
		if folder:
			wave.save_to_wav("%s/%s.wav" % [folder, ground])
	expect("each foot at its own moment", moments.size() > 10 and both[0] == 0, "%d steps, %d together" % [moments.size(), both[0]])
	_shores(main)
	await _things(main)
	print("sounds: %s" % ("all good" if failures == 0 else "%d failures" % failures))
	get_tree().quit(mini(failures, 1))


## Low flat shores, dry and without snow: sand on some, pebbles on others.
func _shores(main: Node) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 5
	var heard := {}
	for k in 60000:
		var at := Vector3(random.randf_range(-12900, 12900), 0, random.randf_range(-7000, 7000))
		at.y = main.world.height(at.x, at.z)
		var ground: Vector4 = main.world.ground(at.x, at.z)
		if at.y > 0.3 and at.y < 1.6 and main.world.normal(at.x, at.z).y > 0.9 and ground.w < 12.0 and ground.x > 1.0:
			var sound: String = main.landscape.footing(at)
			heard[sound] = heard.get(sound, 0) + 1
	expect("shores of sand and of pebbles", heard.get("sand", 0) > 0 and heard.get("gravel", 0) > 0 and heard.size() == 2, heard)


## Feet on a rock, a stump or a fallen trunk do not sound of the ground below.
func _things(main: Node) -> void:
	var player: Player = main.player
	var random := RandomNumberGenerator.new()
	random.seed = 6
	var left: Array[String] = ["boulder", "stump", "log"]
	for k in 4000:
		var x := random.randf_range(-12900, 12900)
		var z := random.randf_range(-7000, 7000)
		var y: float = main.world.height(x, z)
		if left.is_empty():
			break
		if y < 4.0 or main.landscape.footing(Vector3(x, y, z)) not in ["litter", "needles", "grass"]:
			continue
		for t: Dictionary in main.landscape.forest.things(Vector3(x, y, z), 30.0):
			var below := Vector3(t.place.x, main.world.height(t.place.x, t.place.z), t.place.z)
			if t.what not in left or t.height < 0.4 or main.landscape.footing(below) not in ["litter", "needles", "grass"]:
				continue
			player.position = below + Vector3(0, t.height + 1.0, 0)
			player.velocity = Vector3.ZERO
			await get_tree().create_timer(1.2).timeout
			if player.position.distance_to(t.place) > t.height + 0.3 or player.position.y < below.y + 0.2:
				continue
			for voice in main.landscape.sounds._voices:
				voice.stop()
			player._tread(2.0)
			var played: AudioStream = main.landscape.sounds._voices[0].stream
			expect("on a %s" % t.what, main.landscape.forest.under(player.position) == t.what and played in main.landscape.sounds.takes.step_stone,
				"%s, %.2f m over %s" % [main.landscape.footing(player.position), player.position.y - below.y, main.landscape.footing(below)])
			left.erase(t.what)
			break
	expect("a rock, a stump and a trunk to stand on", left.is_empty(), left)
