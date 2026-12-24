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
	expect("both feet at their own moment", player.body._contacts.walk[0] != player.body._contacts.walk[1], player.body._contacts)
	var steps := [0]
	player.body.stepped.connect(func(_pace: float) -> void: steps[0] += 1)
	var record := AudioEffectRecord.new()
	AudioServer.add_bus_effect(0, record)
	var found := {}
	var random := RandomNumberGenerator.new()
	random.seed = 3
	for k in 60000:
		var at := Vector3(random.randf_range(-7000, 7000), 0, random.randf_range(-7000, 7000))
		if main.world.height(at.x, at.z) > 0.4:
			var ground: String = main.landscape.footing(at)
			if not found.has(ground) and main.landscape.footing(at + Vector3(0, 0, -6)) == ground:
				found[ground] = at
	print("sounds: grounds found ", found.keys())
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
	print("sounds: %s" % ("all good" if failures == 0 else "%d failures" % failures))
	get_tree().quit(mini(failures, 1))
