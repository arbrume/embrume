## Does everything the castaway can do: ashore, in a fight, asleep and aboard.
##
## Run with `-- --new --script=res://checks/deeds.gd --who=man`; `--parts=work,fight,bed,aboard` plays
## a part, `--pictures=FOLDER` keeps moments of each.
extends "res://checks/play.gd"

## From the castaway: aside, up and ahead.
var _lens := Vector3(2.6, 0.6, 2.4)
var _filming := false
var _eyes := Camera3D.new()


func _init() -> void:
	called = "deeds"
	parts = ["work", "fight", "bed", "aboard"]


func run(main: Node) -> void:
	main.menu.values.third = true
	main.sky.hours = 11.0
	main.sky.speed = 0.0
	main.thoughts.said.assign(Thoughts.LINES.keys())
	add_child(_eyes)
	_eyes.fov = 50
	process_priority = 10
	await super(main)


func _process(_delta: float) -> void:
	if _filming:
		var body: Character = game.player.body
		var at := body.global_position + Vector3(0, 0.9, 0)
		var level := Basis(Vector3.UP, body.global_rotation.y)
		_eyes.global_position = at + level * Vector3(_lens.x, _lens.y, -_lens.z)
		_eyes.look_at(at)
		_eyes.make_current()


## Moments of what goes on, evenly spread over so many seconds.
func moments(title: String, seconds: float, count := 4) -> void:
	_filming = folder != ""
	for k in count:
		await wait(seconds / (count + 1))
		if folder != "":
			get_viewport().get_texture().get_image().save_png("%s/%s-%d.png" % [folder, title, k])
	await wait(seconds / (count + 1))
	_filming = false
	game.camera.make_current()


## Height of a bone over the feet of the castaway.
func high(bone: String) -> float:
	var bones: Skeleton3D = game.player.body.skeleton()
	return (bones.global_transform * bones.get_bone_global_pose(bones.find_bone(bone))).origin.y - game.player.position.y


## From the left hand to its place on the handle of the tool in the right one.
func gap(tool: String) -> float:
	var body: Character = game.player.body
	return body.grasp(0).distance_to(body.tool(tool).global_transform * Vector3(0, Character.PAIRED[tool], 0))


func work() -> void:
	var player: Player = game.player
	stand(clearing(8.0))
	for key: String in ["axe", "rod", "spear"]:
		player.bag[key] = 1
	await wait(1.0)
	var home := player.position
	for one: Array in [["axe", "chop"], ["rod", "cast"], ["rod", "angle"], ["rod", "reel"], ["spear", "throw"], ["axe", "build"], ["axe", "gather"], ["axe", "pluck"], ["axe", "eat"]]:
		player.take_tool(Player.TOOLS.find(one[0]))
		await wait(0.4)
		player.body.act(one[1])
		var long := minf(player.body._mover.left(), 2.0)
		moments(one[1], long)
		await wait(long * 0.5)
		if one[1] in ["chop", "cast", "angle", "reel"]:
			check(gap(one[0]) < 0.06, "%s: both hands on the handle, %.0f mm off" % [one[1], gap(one[0]) * 1000])
		else:
			check(player.body.acting(one[1]), "%s: goes on" % one[1])
		await wait(long * 0.5 + 0.3)
		player.body.keep("")
		await wait(0.4)
		check(not player.body.acting() and high("pelvis") > 0.8, "%s: is over, %.2f m from the hips to the ground" % [one[1], high("pelvis")])
	check(player.position.distance_to(home) < 0.05, "work keeps the castaway in place")
	# On the way, the legs go on.
	player.take_tool(0)
	Input.action_press("forward")
	await wait(1.0)
	player.body.act("chop")
	var from := player.position
	moments("chop-on-the-way", 0.5, 3)
	await wait(0.5)
	check(player.position.distance_to(from) > 0.5, "chopping on the way, %.2f m in half a second" % player.position.distance_to(from))
	Input.action_release("forward")
	await wait(0.8)


func fight() -> void:
	var player: Player = game.player
	stand(clearing(8.0))
	player.bag["axe"] = 1
	player.yaw = 0.0
	player._facing = 0.0
	await wait(1.0)
	for deed: String in ["strike", "dodge", "dodge_left", "dodge_right", "dodge_back", "dodge_forward", "thrust", "guard_axe", "guard_spear", "guard_bare", "parry", "stagger", "fall", "rise"]:
		var from := player.position
		player.body.act(deed)
		var long := minf(player.body._mover.left(), 2.0)
		moments(deed, long, 6)
		await wait(long * 0.5)
		if deed == "fall":
			await wait(long * 0.5 + 0.8)
			check(player.body.down() and high("head") < 0.5, "fall: lies, the head at %.2f m" % high("head"))
			Input.action_press("forward")
			var there := player.position
			await wait(0.5)
			Input.action_release("forward")
			check(player.position.distance_to(there) < 0.05, "who lies does not walk")
			continue
		if deed.begins_with("guard"):
			Input.action_press("forward")
			await wait(1.0)
			Input.action_release("forward")
			check(player.body.acting(deed) and from.distance_to(player.position) > 0.5, "%s: held while walking %.1f m" % [deed, from.distance_to(player.position)])
			player.body.leave()
		await wait(long * 0.5 + 0.5)
		var way := player.position - from
		print("      %s: %.2f s, %.2f m to the right, %.2f m ahead" % [deed, long, way.x, -way.z])
		check(not player.body.acting() and high("pelvis") > 0.8, "%s: stands again" % deed)
		if deed.begins_with("dodge"):
			var far := Vector2(way.x, way.z).length()
			check(far > 2.0 and far < 2.6, "%s: carries the castaway %.2f m" % [deed, far])


func bed() -> void:
	var player: Player = game.player
	stand(clearing(8.0))
	await wait(0.5)
	var at := Transform3D(Basis(), player.position + Vector3(1.6, 0, 0))
	var resting := Resting.new()
	add_child(resting)
	_lens = Vector3(2.4, 1.6, 0.4)
	resting.setup(player, at)
	moments("lie", Resting.SHUT, 6)
	await wait(Resting.SHUT - 0.3)
	check(high("head") < 0.9 and high("pelvis") < 0.7, "lies in bed, the head at %.2f m" % high("head"))
	await wait(0.5)
	moments("get-up", Resting.OPEN - Resting.SHUT, 6)
	await resting.up
	await wait(0.5)
	check(high("pelvis") > 0.8, "and stands in the morning")
	resting.queue_free()
	_lens = Vector3(2.6, 0.6, 2.4)


func aboard() -> void:
	var player: Player = game.player
	var shore: Vector3 = game.crafting.home
	var out := shore
	for k in 400:
		var p := shore + Vector3(cos(k * 2.4), 0, sin(k * 2.4)) * sqrt(k) * 14.0
		if game.world.height(p.x, p.z) < -4.0:
			out = p
			break
	for kind: String in ["dugout", "raft", "karve"]:
		var boat: Boat = game.crafting.launch(kind, 1, Vector3(out.x, 0.6, out.z), 0.0)
		player.board(boat)
		await wait(2.0)
		_lens = Vector3(3.0, 0.5, 2.0)
		await moments("%s-rests" % kind, 0.6, 1)
		for one: Array in [["forward", "paddles"], ["right", "steers"], ["hoist", "hoists"]]:
			if one[0] == "hoist" and boat.sail >= 1.0 or kind == "dugout" and one[0] == "hoist":
				continue
			Input.action_press(one[0])
			moments("%s-%s" % [kind, one[1]], 1.6, 3)
			await wait(1.0)
			var handling: Handling = player._handling
			var hand := player.body.grasp(1)
			if one[0] == "forward":
				check(handling._paddle.visible, "%s: the paddle is in the hands" % kind)
			elif one[0] == "right" and Handling.OARS.has(kind):
				var at: Array = Handling.OARS[kind]
				var grip := handling._oar.global_transform * ((at[0] as Vector3) - (at[1] as Vector3))
				check(hand.distance_to(grip) < 0.08, "%s: the hand holds the oar, %.0f mm off" % [kind, hand.distance_to(grip) * 1000])
			elif one[0] == "hoist":
				check(handling._rope.visible, "%s: hauls at the rope" % kind)
			await wait(0.6)
			Input.action_release(one[0])
			await wait(0.4)
		player.leave()
		boat.queue_free()
		game.crafting.boats.erase(boat)
		await wait(0.3)
	check(not player.body.acting(), "ashore the hands are free")
