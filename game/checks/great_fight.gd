## Fights the great bear with the keys of the game: with care, without care, and not at all.
##
## Run with `-- --new --script=res://checks/great_fight.gd`; `--parts=careful,careless,still,leaves,stays` plays a
## part, `--seed=N` another course of the fight, `--pictures=FOLDER` shows moments of it.
extends "res://checks/play.gd"

const KEYS := {forward = Vector2(0, -1), back = Vector2(0, 1), left = Vector2(-1, 0), right = Vector2(1, 0)}

var _great: GreatBear
var _middle := Vector3.INF
var _seed := 1
var _shown := {}


func _init() -> void:
	called = "great fight"
	parts = ["careful", "careless", "still", "leaves", "stays"]


func run(main: Node) -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--seed="):
			_seed = int(argument.trim_prefix("--seed="))
	main.landscape.forest.hide()
	await super(main)


## An arena of 13 m with four pillars on open ground, the bear asleep in it.
func _arena() -> void:
	var player: Player = game.player
	if _great:
		_great.queue_free()
	if _middle == Vector3.INF:
		_middle = clearing(15.0)
	game.sky.speed = 0.0
	game.sky.hours = floorf(game.sky.hours / 24.0) * 24.0 + 11.0
	var pillars: Array[Vector3] = []
	for k in 4:
		var at := _middle + Vector3(cos(k * TAU / 4 + 0.5), 0, sin(k * TAU / 4 + 0.5)) * 7.5
		at.y = game.world.height(at.x, at.z)
		pillars.append(Vector3(at.x, 0.8, at.z))
		var stone := MeshInstance3D.new()
		stone.mesh = CylinderMesh.new()
		stone.mesh.top_radius = 0.7
		stone.mesh.bottom_radius = 0.85
		stone.mesh.height = 7.0
		stone.material_override = Landscape.plain(Color(0.36, 0.34, 0.32), 0.9)
		game.add_child(stone)
		stone.global_position = at + Vector3(0, 2.5, 0)
	_great = GreatBear.new()
	game.add_child(_great)
	_great.setup(game.landscape, player, _middle, 13.0, pillars)
	_great.random.seed = _seed
	player.bag.clear()
	player.gain("axe")
	player.gain("spear")
	player.gain("bandage", 6)
	player.take_tool(0)
	player.fighting.rest(1.0)
	player.health = 100.0
	player.stamina = 100.0
	player.food = 90.0
	player.warmth = 90.0
	stand(_middle + Vector3(0, 0, 14.5))


## Presses the keys that lead along `way`, as the castaway looks now.
func _keys(way: Vector3, run_there := false) -> void:
	var local := Basis(Vector3.UP, game.player.yaw).inverse() * way.normalized()
	for key: String in KEYS:
		if Vector2(local.x, local.z).dot(KEYS[key]) > 0.4 and way.length() > 0.1:
			Input.action_press(key)
		else:
			Input.action_release(key)
	if run_there:
		Input.action_press("run")
	else:
		Input.action_release("run")


func _aim() -> void:
	var player: Player = game.player
	var to: Vector3 = _great.bear.middle() - game.camera.global_position
	player.yaw = atan2(-to.x, -to.z)
	player.pitch = atan2(to.y, Vector2(to.x, to.z).length())


## Fights until one of the two is dead, or the time is up. Gives who won, the seconds and the bandages.
func _fight(care: bool, limit: float) -> Dictionary:
	var player: Player = game.player
	var past := 0.0
	var hits := {}
	var health := player.health
	var bandages: int = player.bag.get("bandage", 0)
	var phases := {}
	var told := 0.0
	while past < limit:
		await get_tree().process_frame
		past += minf(get_process_delta_time(), 0.1)
		if _great.mood == "dead":
			_keys(Vector3.ZERO)
			return {won = true, seconds = past, health = player.health, bandages = bandages - player.bag.get("bandage", 0), hits = hits, phases = phases}
		if player.position.distance_to(_middle) > 40.0:
			_keys(Vector3.ZERO)
			return {won = false, seconds = past, left = _great.share(), hits = hits, phases = phases}
		if folder != "" and past > told:
			told += 10.0
			print("      %3.0f s: bear %s %s %.0f%%, %.1f m away, health %.0f, wounds %.0f, stamina %.0f, %s at %s" % [past, _great.mood, _great.bear.act, _great.share() * 100.0,
				player.position.distance_to(_great.at), player.health, player.fighting.wounds, player.stamina, player.tool, (player.position - _middle).snapped(Vector3.ONE * 0.1)])
		phases[_great.phase] = phases.get(_great.phase, snappedf(past, 1.0))
		if player.health < health - 4.0:
			var by: String = _great.mood if _great.mood == "charges" else _great.bear.act
			hits[by] = hits.get(by, 0) + 1
		health = player.health
		_aim()
		if care:
			_careful()
		else:
			_careless()
		var moment: String = _great.mood if _great.mood != "fights" else _great.bear.act
		if folder != "" and moment != "" and not _shown.has(moment) and (moment != "slam" or _great.bear.moment > 1.5) and player.position.distance_to(_great.at) < 8.0:
			_shown[moment] = true
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg("%s/fight_%s.jpg" % [folder, moment], 0.9)
	_keys(Vector3.ZERO)
	return {won = false, seconds = past, left = _great.share(), hits = hits, phases = phases}


func _strike_if_near(away: float) -> void:
	if away < Blows.REACH.axe + _great.bear.girth() - 0.15 and game.player.stamina > 10.0:
		game.player.swing()


func _careless() -> void:
	var to: Vector3 = (_great.at - game.player.position) * Vector3(1, 0, 1)
	_keys(to if to.length() > 2.4 else Vector3.ZERO, to.length() > 6.0)
	_strike_if_near((_great.bear.middle() - game.player.head()).length())


## Leaps from the paw, puts a pillar between itself and a charge, and strikes when the bear is open.
func _careful() -> void:
	var player: Player = game.player
	var to: Vector3 = (_great.at - player.position) * Vector3(1, 0, 1)
	var away := to.length()
	var side := Vector3(-to.z, 0, to.x).normalized()
	# Backwards, but not out of the arena.
	var from_middle: Vector3 = (player.position - _middle) * Vector3(1, 0, 1)
	var back := -to.normalized()
	if from_middle.length() > 9.0:
		if side.dot(from_middle) > 0.0:
			side = -side
		back = (back * 0.4 + side - from_middle.normalized() * 0.5).normalized()
	var act := _great.bear.act
	var moment := _great.bear.moment
	if _great.mood == "charges":
		_keys(side)
		if away < 5.0:
			player.fighting.dodge()
		return
	if act == "ready" and _great.mood == "fights":
		# The far side of the pillar that is closest.
		var best := Vector3.ZERO
		for p in _great.pillars:
			var behind: Vector3 = p + ((p - _great.at) * Vector3(1, 0, 1)).normalized() * 1.7
			if best == Vector3.ZERO or behind.distance_to(player.position) < best.distance_to(player.position):
				best = behind
		_keys((best - player.position) * Vector3(1, 0, 1), true)
		return
	if act == "swipe" and _great.mood == "fights":
		_keys(back)
		if moment > Bear.ACTS.swipe.hits[0] - 0.12 and moment < Bear.ACTS.swipe.hits[1]:
			player.fighting.dodge()
		return
	if act == "slam" and _great.mood == "fights":
		_keys(back, true)
		if moment > Bear.ACTS.slam.hits[0] - 0.10 and moment < Bear.ACTS.slam.hits[1]:
			player.fighting.dodge()
		return
	var open := _great.mood in ["staggers", "rests"]
	if player.fighting.wounds > 30.0 and away > 5.0 and player.has("bandage") and not open:
		player.fighting.bandage()
	if player.stamina < 35.0 and not open:
		_keys(back if away < 7.0 else Vector3.ZERO)
		return
	_keys(to if away > 2.5 else Vector3.ZERO, away > 5.0)
	_strike_if_near((_great.bear.middle() - player.head()).length())


func careful() -> void:
	_arena()
	var out := await _fight(true, 180.0)
	print("      ", out)
	check(out.won, "one who dodges wins with an axe and bandages")
	if out.won:
		check(out.phases.size() == 3, "after all three phases")
		check(out.seconds > 45.0, "and it takes a while: %.0f s" % out.seconds)


func careless() -> void:
	_arena()
	var out := await _fight(false, 240.0)
	print("      ", out)
	check(not out.won, "one who only strikes loses")


func still() -> void:
	_arena()
	stand(_middle + Vector3(0, 0, 7.0))
	var past := 0.0
	while past < 90.0 and game.player.position.distance_to(_middle) < 40.0:
		await get_tree().process_frame
		past += get_process_delta_time()
	check(game.player.position.distance_to(_middle) > 40.0, "one who stands still dies after %.0f s" % past)
	check(_great.share() > 0.99, "without a scratch on it")


func _until(what: Callable, seconds: float) -> bool:
	var past := 0.0
	while past < seconds and not what.call():
		await get_tree().process_frame
		past += get_process_delta_time()
	return what.call()


func leaves() -> void:
	_arena()
	check(not await _until(func() -> bool: return _great.mood != "asleep", 3.0), "it sleeps while nobody is close")
	await picture("asleep")
	_great.bear.struck(60.0, game.player.position)
	check(_great.mood == "wakes" and _great.health < GreatBear.HEALTH, "a spear from afar wakes it")
	await _until(func() -> bool: return _great.mood == "fights", 8.0)
	_great.at = _middle + Vector3(6, 0, 0)
	_great.health = GreatBear.HEALTH * 0.3
	stand(_middle + Vector3(0, 0, 30))
	check(await _until(func() -> bool: return _great.mood == "returns", 8.0), "it gives up when one leaves")
	check(await _until(func() -> bool: return _great.mood == "asleep", 15.0), "goes back to its place and sleeps")
	check(await _until(func() -> bool: return _great.share() >= 1.0, 20.0), "and heals")


func stays() -> void:
	_arena()
	var deaths := [0]
	_great.died.connect(func() -> void: deaths[0] += 1)
	check(not _great.awake and not _great.dead, "it sleeps")
	for blow in 80:
		_great.bear.struck(22.0, game.player.position)
		if _great.mood == "dead":
			break
	check(_great.dead and deaths[0] == 1, "it dies, and says so once")
	await wait(3.0)
	_again()
	stand(_middle + Vector3(0, 0, 2.6))
	await wait(0.5)
	check(_great.dead, "it is dead in the game read back")
	look_at_point(_great.at + Vector3(0, 0.6, 0))
	await picture("dead")
	var offer: Dictionary = game.player.offer()
	print("      ", offer.get("text", "nothing"))
	if offer.has("act"):
		offer.act.call()
	check(game.player.has("great_claw") and game.player.has("bear_hide", 6) and game.player.has("fat", 8), "it leaves hides, fat and a claw")
	_again()
	await wait(0.3)
	check(_great.dead and _great.bear == null, "and nothing is left of it once taken")


## Puts another in its place, from what is saved of it.
func _again() -> void:
	var state: Dictionary = JSON.parse_string(JSON.stringify(_great.written()))
	var pillars := _great.pillars
	_great.queue_free()
	_great = GreatBear.new()
	game.add_child(_great)
	_great.setup(game.landscape, game.player, _middle, 13.0, pillars)
	_great.restore(state)
