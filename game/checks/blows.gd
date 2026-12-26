## Gives and takes blows: what each costs, the block, the dodge, wounds and what heals them, falls.
##
## Run with `-- --new --script=res://checks/blows.gd`; `--pictures=FOLDER` shows them.
extends "res://checks/play.gd"


## Something to strike that keeps count.
class Dummy extends Node3D:
	var got: Array[float] = []

	func struck(amount: float, _from: Vector3) -> void:
		got.append(amount)

	func middle() -> Vector3:
		return global_position + Vector3(0, 1.0, 0)

	func girth() -> float:
		return 0.4


func _init() -> void:
	called = "blows"
	parts = ["rules", "taken", "wounds", "given", "deer", "falls", "thrown", "kept"]


func rules() -> void:
	var state := {dodging = false, guard = false, armed = true, stamina = 100.0}
	var bare := Blows.taken(20.0, 1.0, state)
	check(bare.kind == "hit" and bare.harm == 20.0 and bare.stun > 0.0 and not bare.down, "a swipe hurts and staggers: %s" % bare)
	check(Blows.taken(45.0, 1.0, state).down, "a charge throws down")
	check(Blows.taken(4.0, 1.0, state).stun == 0.0, "a scratch does not stagger")
	state.guard = true
	var held := Blows.taken(20.0, 1.0, state)
	check(held.kind == "blocked" and held.harm < 6.0 and held.stamina > 5.0 and held.stun == 0.0, "a raised axe holds most of it back: %s" % held)
	check(Blows.taken(20.0, -1.0, state).harm == 20.0, "not from behind")
	state.stamina = 3.0
	var broken := Blows.taken(20.0, 1.0, state)
	check(broken.kind == "broken" and broken.harm > held.harm and broken.stun > 0.0, "a tired guard breaks: %s" % broken)
	state.dodging = true
	check(Blows.taken(20.0, 1.0, state).harm == 0.0, "a dodge avoids it")


func fresh() -> void:
	var player: Player = game.player
	player.fighting.rest(1.0)
	player.health = 100.0
	player.stamina = 100.0
	player.food = 60.0
	player.warmth = 90.0
	player.soaked = 0.0


func ahead_of(reach: float) -> Vector3:
	return game.player.position + Basis(Vector3.UP, game.player.yaw) * Vector3(0, 0, -reach)


func taken() -> void:
	var player: Player = game.player
	var fighting := player.fighting
	stand(game.crafting.home)
	player.pitch = 0.0
	fresh()
	player.hurt(25.0, ahead_of(-2.0), "a bear")
	check(is_equal_approx(player.health, 75.0) and fighting.wounds > 10.0, "from behind: health %.0f, wounds %.0f" % [player.health, fighting.wounds])
	check(fighting.stun > 0.3, "staggers for %.1f s" % fighting.stun)
	var was := player.position
	Input.action_press("forward")
	await wait(0.15)
	await picture_now("hurt")
	check(fighting.helpless() and not fighting.dodge() , "no power over the body meanwhile")
	await wait(1.2)
	Input.action_release("forward")
	check(not fighting.helpless() and player.position.distance_to(was) > 0.5, "then walks on")
	player.gain("axe")
	player.take_tool(0)
	fresh()
	fighting.raise(true)
	player.hurt(25.0, ahead_of(2.0), "a bear")
	check(player.health > 90.0 and player.stamina < 90.0, "blocked: health %.0f, stamina %.0f" % [player.health, player.stamina])
	await wait(0.2)
	await picture_now("guard")
	fighting.raise(false)
	fresh()
	await wait(0.8)
	was = player.position
	check(fighting.dodge() and player.stamina < 90.0, "a dodge costs stamina: %.0f left" % player.stamina)
	await wait(0.1)
	player.hurt(25.0, ahead_of(2.0), "a bear")
	check(player.health == 100.0, "and nothing touches the castaway")
	await wait(1.0)
	var leap := player.position.distance_to(was)
	check(leap > 1.2 and leap < 4.0, "it leads %.1f m back" % leap)
	player.stamina = 5.0
	check(not fighting.dodge(), "too tired for another")
	fresh()
	game.menu.values.third = false
	player.health = 18.0
	await wait(0.4)
	await picture_now("low")
	game.menu.values.third = true
	player.hurt(60.0, ahead_of(2.0), "a bear")
	check(player.health == 60.0 and fighting.wounds == 0.0 and game.fallen.markers.size() == 1, "one dies of it, and wakes without wounds")
	game.fallen.restore([])
	await wait(Passing.LONG)


## A picture of this very moment.
func picture_now(title: String) -> void:
	if folder != "":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [folder, title])


func wounds() -> void:
	var player: Player = game.player
	var fighting := player.fighting
	stand(game.crafting.home)
	fresh()
	player.hurt(40.0, null, "a fall")
	var open := fighting.wounds
	game.sky.speed = 20.0
	await wait(10.0)
	check(player.health <= fighting.most() + 0.01 and player.health > 65.0, "health comes back up to the wounds: %.0f of %.0f" % [player.health, fighting.most()])
	check(fighting.wounds < open and fighting.wounds > 0.0, "they close slowly: %.1f to %.1f in %.0f min" % [open, fighting.wounds, 200.0 / 60.0])
	game.sky.speed = 1.0
	player.bag.clear()
	check(not fighting.bandage(), "no bandage in the bag")
	player.gain("cloth")
	game.crafting.make(recipe("bandage"))
	check(player.has("bandage", 2), "a cloth makes two")
	var before := fighting.wounds
	await wait(0.3)
	await picture("wounded")
	check(fighting.bandage() and fighting.wounds < before and player.bag.bandage == 1, "one closes the wounds: %.1f" % fighting.wounds)
	check(fighting.wounds > 0.0 or not fighting.bandage(), "the other is kept while there are none")
	fresh()
	player.hurt(60.0, null, "a fall")
	open = fighting.wounds
	game.sky.hours = floorf(game.sky.hours / 24.0) * 24.0 + 22.0
	game.crafting.sleep()
	check(fighting.wounds < open * 0.5, "a night's sleep closes most: %.0f to %.0f" % [open, fighting.wounds])
	fresh()
	player.health = 50.0
	player.gain("cooked_venison")
	player.eat("cooked_venison")
	check(player.health > 54.0, "a meal helps: %.0f" % player.health)


func given() -> void:
	var player: Player = game.player
	stand(clearing(6.0))
	player.pitch = 0.0
	player.bag.clear()
	for tool: String in ["axe", "spear"]:
		player.gain(tool)
	var dummy := Dummy.new()
	game.add_child(dummy)
	dummy.add_to_group(Blows.GROUP)
	for weapon: Array in [[0, "axe", Blows.AXE], [2, "spear", Blows.SPEAR]]:
		fresh()
		player.take_tool(weapon[0])
		dummy.got.clear()
		dummy.global_position = ahead_of(1.8)
		look_at_point(dummy.middle())
		player.swing()
		check(dummy.got.is_empty() and player.stamina < 97.0, "the blow of the %s takes a moment, and strength" % weapon[1])
		await wait(0.55)
		check(dummy.got == [weapon[2]] and player.has(weapon[1]), "then lands with %s" % [dummy.got])
		await wait(0.55)
		dummy.got.clear()
		player.swing()
		dummy.global_position = ahead_of(9.0)
		await wait(0.55)
		check(dummy.got.is_empty(), "and misses one who steps back")
		await wait(0.3)
	dummy.global_position = ahead_of(8.0)
	dummy.global_position.y = game.world.height(dummy.global_position.x, dummy.global_position.z)
	look_at_point(dummy.middle())
	player.swing()
	check(player.has("spear"), "from farther, the arm is drawn back")
	# The camera still comes to its place: keep the aim on the mark.
	for k in 6:
		await wait(0.1)
		look_at_point(dummy.middle())
	check(not player.has("spear"), "and the spear is thrown")
	await wait(1.0)
	var spear: Vector3 = game.herds._spears[-1].at
	check(dummy.got == [Blows.THROWN], "and hits: %s, the spear lies %.1f m from the mark" % [dummy.got, spear.distance_to(dummy.middle())])
	dummy.queue_free()


func deer() -> void:
	var player: Player = game.player
	var herds: Herds = game.herds
	stand(clearing(6.0))
	player.bag.clear()
	player.gain("axe")
	player.take_tool(0)
	fresh()
	var one := herds.add("red_deer", player.position + Vector3(1.9, 0, 0), true)
	look_at_point(one.node.middle())
	player.swing()
	await wait(0.55)
	check(one.health < 40.0 and one.mood == "flee", "an axe wounds a stag, which runs: %.0f left" % one.health)
	one.node.struck(Blows.SPEAR, player.position)
	check(one.mood == "dead" and not one.node.is_in_group(Blows.GROUP), "the next blow brings it down")


func falls() -> void:
	var player: Player = game.player
	var spot := clearing(6.0)
	for drop: Array in [[1.0, 0.0, 0.0], [2.4, 0.0, 1.0], [5.0, 8.0, 35.0], [9.0, 50.0, 100.0]]:
		stand(spot)
		fresh()
		player.position.y += drop[0]
		player._airborne = true
		await wait(1.9)
		var cost := 100.0 - player.health if game.fallen.markers.is_empty() else 100.0
		check(cost >= drop[1] and cost <= drop[2], "a fall of %.1f m costs %.0f" % [drop[0], cost])
	game.fallen.restore([])


## Thrown down, one gets up again: on land, struck while lying, in water and after a death.
func thrown() -> void:
	var player: Player = game.player
	var fighting := player.fighting
	var out := water()
	var off: Vector3 = ((out - game._beach) * Vector3(1, 0, 1)).normalized()
	while game.world.height(out.x, out.z) > -4.0:
		out += off * 4.0
	for how: String in ["on land", "struck again", "in water", "by a death"]:
		stand(game._beach)
		fresh()
		await wait(1.0)
		fighting.shake(1.6, true)
		await wait(0.4)
		check(fighting.helpless() and not fighting.dodge() and not fighting.guard, "%s: thrown down" % how)
		match how:
			"struck again": player.hurt(20.0, ahead_of(2.0), "a bear")
			"in water": player.position = Vector3(out.x, 0.0, out.z)
			"by a death": player.ail(500.0, "cold")
		await wait(4.5)
		var was := player.position
		Input.action_press("forward")
		await wait(1.5)
		Input.action_release("forward")
		check(not fighting.helpless() and player.position.distance_to(was) > 0.7, "and up again, %.1f m on" % player.position.distance_to(was))
	game.fallen.restore([])


func kept() -> void:
	var player: Player = game.player
	fresh()
	player.fighting.wounds = 23.0
	check(Saving.write(game), "the game was saved")
	player.fighting.wounds = 0.0
	check(Saving.read(game) and absf(player.fighting.wounds - 23.0) < 0.01, "wounds are read back")
