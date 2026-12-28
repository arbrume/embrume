## Hands the game over to a second one, which waits, takes over and goes on.
##
## Run with `-- --new --script=res://checks/handover.gd --who=man`. The second game runs this script too.
extends "res://checks/play.gd"

const LOG := "user://check-handover.log"
const WHO := "user://check-handover-who.txt"


func run(main: Node) -> void:
	game = main
	if game._resume != "":
		await _goes_on()
	else:
		await _hands_over()
	get_tree().quit(mini(failures, 1))


func _hands_over() -> void:
	Saving.path = "user://check-%d.json" % OS.get_process_id()
	for file: String in [Live.READY, Live.HANDOVER, Live.PARCEL, LOG]:
		DirAccess.remove_absolute(file)
	await wait(1.0)
	var eye: Vector3 = game.camera.global_position
	var arguments: PackedStringArray = [
		"--path", ProjectSettings.globalize_path("res://"), "--audio-driver", "Dummy", "--resolution", "1280x720",
		"--log-file", ProjectSettings.globalize_path(LOG), "--", "--resume=%f,%f,%f" % [eye.x, eye.y, eye.z],
		"--world=" + game.folder, "--data=" + game.data, "--script=res://checks/handover.gd",
	]
	if Trial.on:
		arguments.append("--test")
	var second := OS.create_process(OS.get_executable_path(), arguments)
	var left := 240.0
	while left > 0.0 and OS.is_process_running(second) and not FileAccess.file_exists(Live.READY):
		await wait(0.5)
		left -= 0.5
	check(FileAccess.file_exists(Live.READY), "the second game waits after %.0f s" % (240.0 - left))
	# It runs for some seconds before it has a castaway.
	await wait(3.0)
	game.thoughts.said.assign(["sand"])
	game.thoughts.waiting.assign(["how", "hello", "plan"])
	game.player.gain("stone", 7)
	if Trial.on:
		Trial.safe = true
		Trial.last = {sort = "weather", name = "Storm now"}
		game.trial.weather("Storm now")
	FileAccess.open(WHO, FileAccess.WRITE).store_string(game.player.body.who)
	var live := Live.new()
	live.game = game
	live._pack()
	live.free()
	while left > 0.0 and OS.is_process_running(second):
		await wait(0.5)
		left -= 0.5
	if OS.is_process_running(second):
		OS.kill(second)
		check(false, "the second game ends")
	var told := FileAccess.get_file_as_string(LOG)
	for line in told.split("\n"):
		if line.begins_with("ok ") or line.begins_with("FAIL"):
			print("      second: ", line)
	check(told.contains("second game: all good"), "the second game went on")
	check(told.count("SCRIPT ERROR") == 0, "%d script errors in it" % told.count("SCRIPT ERROR"))
	if failures > 0:
		print(told.right(3000))
	DirAccess.remove_absolute(LOG)
	DirAccess.remove_absolute(WHO)
	print("handover: %s" % ("all good" if failures == 0 else "%d failures" % failures))


func _goes_on() -> void:
	var thoughts: Thoughts = game.thoughts
	check(game.playing and game.player.has("stone", 7), "it plays, with the same bag")
	var who := FileAccess.get_file_as_string(WHO)
	check(game.player.body.who == who, "the same castaway: %s, before %s" % [game.player.body.who, who])
	if Trial.on:
		# The sky takes its wind in its first frame.
		await wait(0.1)
		check(Trial.safe and Trial.last.get("name") == "Storm now" and game.sky.wind.length() > 20.0, "without damage and in the storm, as before")
		check(game.landscape.sea.significant_height() > 1.5, "over a sea that fits it, %.1f m" % game.landscape.sea.significant_height())
	check("sand" in thoughts.said and not "plan" in thoughts.said, "said so far: %s, to come: %s" % [thoughts.said, thoughts.waiting])
	var left := 60.0
	while left > 0.0 and not "plan" in thoughts.said:
		await wait(0.2)
		left -= 0.2
	check(thoughts.said == Thoughts.WAKING, "the rest is said, once each: %s" % [thoughts.said])
	print("second game: %s" % ("all good" if failures == 0 else "%d failures" % failures))
