## Looks at the castaway: the choice at the start, every movement, and the camera behind.
##
## Run with `-- --new --script=res://checks/castaway.gd --who=woman`; `--pictures=FOLDER` keeps
## what it sees.
extends "res://checks/play.gd"


func run(main: Node) -> void:
	game = main
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--pictures="):
			folder = argument.trim_prefix("--pictures=")
	Saving.path = "user://check-%d.json" % OS.get_process_id()
	await choose()
	if folder != "":
		await movements()
	clearance()
	print("castaway: %s" % ("all good" if failures == 0 else "%d failures" % failures))
	get_tree().quit(mini(failures, 1))


func choose() -> void:
	var player: Player = game.player
	var who := player.body.who
	game._choose()
	await wait(1.5)
	await picture("choice")
	var button: Button = game._choice.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text == who.capitalize())[0]
	for down: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.position = get_viewport().get_screen_transform() * button.get_global_rect().get_center()
		click.global_position = click.position
		Input.parse_input_event(click)
		await wait(0.1)
	check(game.playing and player.body.who == who, "a click picks the %s" % who)
	check(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "the mouse turns the view again")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Saving.write(game)
	player.become("man" if who == "woman" else "woman")
	check(Saving.read(game) and player.body.who == who, "the save remembers the %s" % who)
	DirAccess.remove_absolute(Saving.path)


func movements() -> void:
	var player: Player = game.player
	var who := player.body.who
	player.position = game.crafting.home
	player.yaw = 2.4
	player.pitch = -0.12
	await wait(0.8)
	await picture(who + "_idle")
	Input.action_press("forward")
	await wait(1.1)
	await picture(who + "_walk")
	Input.action_press("run")
	await wait(1.0)
	await picture(who + "_run")
	Input.action_press("jump")
	await wait(0.35)
	Input.action_release("jump")
	await picture(who + "_jump")
	Input.action_release("forward")
	Input.action_release("run")
	await wait(1.0)
	player.gain("axe")
	player.swing()
	await wait(0.15)
	snap(who + "_chop")
	await wait(0.6)
	player.body.act("take")
	await wait(0.4)
	snap(who + "_take")
	var shore := water()
	player.position = shore + (shore - game.crafting.home).normalized() * 12.0
	player.position.y = 0.0
	await wait(1.0)
	await picture(who + "_float")
	Input.action_press("forward")
	await wait(1.2)
	await picture(who + "_swim")
	var skeleton: Skeleton3D = player.body.find_children("*", "Skeleton3D", true, false)[0]
	var head := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("head")).origin
	print("      the head of the swimmer is %.2f m over the water" % (head.y - game.landscape.sea_height(head.x, head.z, player.time)))
	Input.action_release("forward")
	for kind: String in Boat.KINDS:
		player.board(game.crafting.launch(kind, 1, player.position + Vector3(0, 1.8, 0), 0.6))
		await wait(1.6)
		await picture(who + "_" + kind)
	player.leave()


## A picture of this very moment.
func snap(called: String) -> void:
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [folder, called])


## The camera behind stays out of the ground, the trunks and the sea wherever one stands.
func clearance() -> void:
	var player: Player = game.player
	var random := RandomNumberGenerator.new()
	random.seed = 5
	var buried := 0
	var drowned := 0
	var inside := 0
	var behind := 0
	var count := 0
	game.menu.values.third = true
	player.third = true
	while count < 1500:
		var at := Vector3(random.randf_range(-7000, 7000), 0, random.randf_range(-7000, 7000))
		at.y = game.world.height(at.x, at.z)
		if at.y < -3.0:
			continue
		count += 1
		player.position = at
		player.velocity = Vector3.ZERO
		player.health = 100.0
		player.warmth = 90.0
		player.yaw = random.randf_range(-PI, PI)
		player.pitch = random.randf_range(-1.4, 1.2)
		for k in 30:
			player.advance(0.1)
		var eye: Vector3 = game.camera.global_position
		var ground: float = game.world.height(eye.x, eye.z)
		buried += int(eye.y < ground + 0.05)
		drowned += int(ground < 0.0 and eye.y < game.landscape.sea_height(eye.x, eye.z, player.time))
		inside += int(Array(game.world.trees_near(eye.x, eye.z, 2.0)).any(func(t: Vector4) -> bool:
			return Vector2(t.x - eye.x, t.y - eye.z).length() < game.woods.diameter(int(t.w), t.z) * 0.5))
		behind += int(player._away > 0.0)
	check(buried == 0 and drowned == 0 and inside == 0, "camera in %d places: %d in the ground, %d under water, %d in a trunk" % [count, buried, drowned, inside])
	print("      %d of them from behind, the others through the eyes for want of room" % behind)
