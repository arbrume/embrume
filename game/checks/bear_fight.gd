## Trial: a bear strikes the castaway and is struck.
extends "res://checks/bears.gd"


func _init() -> void:
	super()
	called = "fight"
	parts = ["fight", "kill"]


func fight() -> void:
	var player: Player = game.player
	for guarded: bool in [false, true]:
		var one := _stage(Vector3(2.2, 0, 0))
		player.gain("axe")
		player.take_tool(0)
		player.fighting.rest(1.0)
		player.stamina = 100.0
		look_at_point(one.node.middle())
		one.known = 1.0
		game.bears._turn_on(one)
		if one.mood != "attack":
			one.mood = "attack"
		var hit: bool = await _until(func() -> bool:
			player.fighting.raise(guarded)
			look_at_point(one.node.middle())
			return player.health < 99.0, 8.0)
		check(hit, "guard %s: a bear's blow: health %.1f, wounds %.1f, stun %.2f, stamina %.0f, down %s" % [guarded, player.health, player.fighting.wounds, player.fighting.stun, player.stamina, player.fighting._down])
		await picture("bear_%s" % guarded)
		await _until(func() -> bool:
			player.fighting.raise(guarded)
			return one.mood == "flee", 14.0)
		check(game.fallen.markers.is_empty(), "after all its blows, %s: health %.0f" % [one.mood, player.health])


func kill() -> void:
	var player: Player = game.player
	var one := _stage(Vector3(7, 0, 0))
	# The bear of the part before is gone only with the next frame.
	await get_tree().process_frame
	player.fighting.rest(1.0)
	player.stamina = 100.0
	player.gain("spear")
	player.take_tool(2)
	look_at_point(one.node.middle())
	player.swing()
	await wait(1.0)
	check(one.health == 70.0, "one thrown spear counts once: %.0f left" % one.health)
	player.gain("axe")
	player.take_tool(0)
	for k in 14:
		if one.mood == "dead":
			break
		player.fighting.stun = 0.0
		player.stamina = 100.0
		player.health = 100.0
		stand(one.at + Vector3(2.0, 0, 0))
		look_at_point(one.node.middle())
		game.bears._turn_on(one)
		await wait(0.5)
		look_at_point(one.node.middle())
		var had: float = one.health
		var gap: float = one.at.distance_to(player.position)
		player.fighting.stun = 0.0
		player._swing = 0.0
		player.swing()
		var cut := [false]
		await _until(func() -> bool:
			cut[0] = cut[0] or (player.fighting.stun > 0.0 and one.health == had)
			return cut[0] or one.health < had, 0.8)
		print("axe: cut short by a blow %s, " % cut[0], "from %.0f to %.0f at %.1f m, %s, held %s, reach %.1f, girth %.1f" % [had, one.health, gap, one.mood, player.held(), Blows.REACH.axe, one.node.girth()])
	check(one.mood == "dead", "the axe brings it down")
	check(not one.node.is_in_group(Blows.GROUP), "a dead one is struck no more")
	var deer: Dictionary = game.herds.add("red_deer", player.position + Vector3(1.9, 0, 0), true)
	deer.node.struck(100.0, player.position)
	await wait(1.5)
	await picture("deer_dead")
	check(deer.mood == "dead", "a deer falls")
