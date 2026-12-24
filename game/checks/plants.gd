## The small plants side by side, in rows of five, with `--pictures=FOLDER`.
##
## Run with `-- --new --script=res://checks/plants.gd`; `--keys=NAME,NAME` for some of them.
extends Node

const KEYS := "meadow_grass,fescue,hair_grass,wild_barley,feather_grass,savanna_grass,beach_grass,wood_sedge,reed,cotton_grass,oxeye_daisy,buttercup,dandelion,poppy,cow_parsley,fireweed,foxglove,bluebell,wood_anemone,lily_of_the_valley,stitchwort,heather,lavender,lantana,heliconia"


func run(main: Node) -> void:
	var folder := ""
	var keys := KEYS.split(",")
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--pictures="):
			folder = argument.trim_prefix("--pictures=")
		elif argument.begins_with("--keys="):
			keys = argument.trim_prefix("--keys=").split(",")
	main.playing = false
	main.hud.visible = false
	main.sky.speed = 0.0
	main.sky.hours = 11.0
	main.player.visible = false
	main.player.put_away()
	# In the air, where nothing else stands.
	var base := Vector3(main.player.position.x, main.player.position.y + 60.0, main.player.position.z)
	var missing := 0
	for first in range(0, keys.size(), 5):
		var row: Array[Node] = []
		for k in range(first, mini(first + 5, keys.size())):
			var mesh: ArrayMesh = main.landscape.forest.thing(keys[k])
			if not mesh:
				missing += 1
				print("FAIL  no plant ", keys[k])
				continue
			var node := MeshInstance3D.new()
			node.mesh = mesh
			# All as high as each other, to compare their shapes.
			node.scale = Vector3.ONE / mesh.get_aabb().end.y
			main.add_child(node)
			node.global_position = base + Vector3((k - first - 2) * 1.15, 0, 0)
			row.append(node)
		main.camera.global_position = base + Vector3(0, 0.9, 3.3)
		main.camera.look_at(base + Vector3(0, 0.5, 0))
		if folder:
			await main.picture("%s/row_%d.png" % [folder, first / 5])
		for node in row:
			node.queue_free()
	if missing == 0:
		print("ok    %d plants" % keys.size())
	print("plants: %s" % ("all good" if missing == 0 else "%d failures" % missing))
	get_tree().quit(mini(missing, 1))
