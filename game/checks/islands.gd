## Lives on the later islands: works every old station, takes every raw thing with its tool, sweats and
## freezes with and without the right clothes, and sails with a tarred hull and a storm sail.
##
## Run with `-- --new --script=res://checks/islands.gd`; `--pictures=FOLDER` shows them, and
## `--parts=kiln,furnace` plays some of it.
extends "res://checks/storm.gd"

const Dummy := preload("res://checks/blows.gd").Dummy


func _init() -> void:
	called = "islands"
	parts = ["kiln", "furnace", "great_loom", "resin_works", "ice_workshop", "seams", "tools", "warm", "heat", "cold", "boats", "kept_all", "leave"]


func kiln() -> void:
	await work("kiln")


func furnace() -> void:
	await work("furnace")


func great_loom() -> void:
	await work("great_loom")


func resin_works() -> void:
	await work("resin_works")


func ice_workshop() -> void:
	await work("ice_workshop")


## Before a station, on its open side, looking at it.
func go_to(kind: String, off := 3.0) -> void:
	var s: Dictionary = game.stations.all[kind]
	stand(s.at + Basis(Vector3.UP, s.yaw) * Vector3(0.5, 0, Graph.STATIONS[kind].room + off))
	look_at_point(s.at + Vector3(0, Graph.STATIONS[kind].tall, 0))
	await wait(1.2)
	while s.node == null:
		await get_tree().process_frame
	look_at_point(s.at + Vector3(0, Graph.STATIONS[kind].tall, 0))


func give(needs: Dictionary, times := 1) -> void:
	for key: String in needs:
		game.player.gain(key, needs[key] * times)


func at_station(kind: String) -> Dictionary:
	return game.stations.offer(game.player, func() -> void: pass)


## Finds a station in ruins, mends, fuels and loads it, waits, and takes out what it made.
func work(kind: String) -> void:
	var player: Player = game.player
	var what: Dictionary = Graph.STATIONS[kind]
	var s: Dictionary = game.stations.all[kind]
	game.sky.hours = 34.0
	game.sky.settle(s.at)
	await go_to(kind, 3.4)
	check(s.at.y > 1.0 and game.stations._rough(s.at) < 1.5, "the %s stands at %s, on ground level to %.2f m" % [kind, s.at.round(), game.stations._rough(s.at)])
	check(s.known, "it is on the map")
	await picture(kind + "_ruined")
	await go_to(kind, 1.6)
	player.bag.clear()
	check(at_station(kind).get("text", "").ends_with("(missing)") and not at_station(kind).has("act"), at_station(kind).get("text", "no offer"))
	give(what.mended)
	at_station(kind).act.call()
	check(s.whole and player.bag.is_empty(), "it takes %s and stands again" % [what.mended])
	if not what.fuel.is_empty():
		give(what.fuel)
		at_station(kind).act.call()
	check(s.fuelled and player.bag.is_empty(), "with fuel in it: %s" % [what.fuel])
	var made: Array = Graph.RECIPES.filter(func(r: Dictionary) -> bool: return r.get("by", "") == kind)
	for r: Dictionary in made:
		give(r.needs, what.batch + 1)
		check(game.crafting.most(r) == what.batch, "%s: %d at once" % [r.name, game.crafting.most(r)])
		game.crafting.make(r, 99)
		check(not s.load.is_empty() and player.has(r.needs.keys()[0]) and game.stations.at_work(s), "it works on them: %s" % at_station(kind).get("text", ""))
		await wait(1.0)
		if r == made[0]:
			await go_to(kind, 3.4)
			await picture(kind + "_working")
			await go_to(kind, 1.6)
		check(not at_station(kind).has("act"), "nothing to take before its time")
		game.sky.hours += r.hours + 0.1
		await wait(0.1)
		player.bag.clear()
		at_station(kind).act.call()
		check(player.bag == {r.key: r.makes * what.batch}, "then out come %s" % [player.bag])
		player.bag.clear()
		give(what.fuel)
		if not what.fuel.is_empty():
			check(game.crafting.can_make(r) != "", "and it wants fuel again")
			at_station(kind).act.call()
	game.sky.hours = 46.5
	game.sky.settle(s.at)
	give(made[0].needs)
	game.crafting.make(made[0])
	await go_to(kind, 3.4)
	await picture(kind + "_night")
	var walked: Vector3 = game.stations.push_out(s.at + Vector3(0.2, 0, 0))
	check(walked.distance_to(s.at) > what.room - 0.01, "nobody walks through it")
	# The game must not stop while a thread makes the shapes.
	s.load = {}
	var usual := await longest_frame(func() -> bool: return true)
	s.node.queue_free()
	s.node = null
	var begun := Time.get_ticks_msec()
	var worst_frame := await longest_frame(func() -> bool: return s.node != null)
	check(worst_frame < usual * 2.5 + 40.0, "stands again after %.1f s, longest frame %.0f ms, %.0f before" % [(Time.get_ticks_msec() - begun) / 1000.0, worst_frame, usual])


## The longest frame in milliseconds, over a second at least and until something is done.
func longest_frame(done: Callable) -> float:
	var out := 0
	var begun := Time.get_ticks_usec()
	var last := begun
	while last - begun < 1000000 or not done.call():
		await get_tree().process_frame
		out = maxi(out, Time.get_ticks_usec() - last)
		last = Time.get_ticks_usec()
	return out / 1000.0


## The closest of a raw thing to its station, after so many others.
func closest(kind: String, middle: Vector3, after := 0) -> Dictionary:
	var center := Vector2i((Vector2(middle.x, middle.z) / Gathering.CELL).round())
	for ring in 300:
		for j in range(-ring, ring + 1):
			for i in range(-ring, ring + 1, 1 if absi(j) == ring else maxi(2 * ring, 1)):
				var found: Dictionary = game.gathering._content(center + Vector2i(i, j))
				if found.get("kind", "") == kind:
					after -= 1
					if after < 0:
						return found
	return {}


func seams() -> void:
	var player: Player = game.player
	for kind: String in Seams.kinds():
		var rule: Dictionary = Graph.FOUND[kind]
		var middle: Vector3 = game._beach
		for station: String in Graph.STATIONS:
			if Graph.STATIONS[station].land == rule.land:
				middle = game.stations.all[station].at
		var found := closest(kind, middle)
		if found.is_empty():
			check(false, "%s within 1.2 km" % kind)
			continue
		game.sky.hours = 34.0
		game.sky.settle(found.at)
		player.bag.clear()
		var offer := {}
		# From any side from which nothing else is in the way; some lie under a bush.
		for k in 36:
			if k % 12 == 0 and k > 0:
				found = closest(kind, middle, k / 12)
				if found.is_empty():
					break
			stand(found.at + Vector3(cos(k * TAU / 12), 0, sin(k * TAU / 12)) * 1.9)
			game.gathering.follow(player.position)
			look_at_point(found.at + Vector3(0, 0.15, 0))
			offer = player.offer()
			if offer.get("text", "").to_lower().contains(Items.ALL[kind].name.to_lower()):
				break
		game.menu.values.third = false
		await wait(1.0)
		if found.is_empty():
			check(false, "%s that one can get at" % kind)
			continue
		look_at_point(found.at + Vector3(0, 0.3, 0))
		await picture("raw_" + kind)
		game.menu.values.third = true
		if rule.has("tool"):
			check(not offer.has("act") and offer.get("text", "").contains("needs"), "%s: %s" % [kind, offer.get("text", "no offer")])
			player.gain(rule.tool)
			offer = player.offer()
		check(offer.has("act"), "%s: %s" % [kind, offer.get("text", "no offer")])
		if offer.has("act"):
			offer.act.call()
			check(player.bag.get(kind, 0) == rule.gives, "gives %d" % player.bag.get(kind, 0))


func tools() -> void:
	var player: Player = game.player
	stand(clearing(6.0))
	player.pitch = 0.0
	player.bag.clear()
	player.gain("bronze_axe")
	player.gain("bronze_spear")
	var dummy := Dummy.new()
	game.add_child(dummy)
	dummy.add_to_group(Blows.GROUP)
	for weapon: Array in [[0, "axe", Blows.AXE], [2, "spear", Blows.SPEAR]]:
		player.fighting.rest(1.0)
		player.stamina = 100.0
		player.take_tool(weapon[0])
		check(player.held() == weapon[1], "the %s of bronze is in hand" % weapon[1])
		dummy.got.clear()
		dummy.global_position = player.position + Basis(Vector3.UP, player.yaw) * Vector3(0, 0, -1.8)
		look_at_point(dummy.middle())
		game.menu.values.third = false
		await picture("bronze_" + weapon[1])
		game.menu.values.third = true
		player.swing()
		await wait(1.1)
		check(dummy.got.size() == 1 and is_equal_approx(dummy.got[0], weapon[2] * Blows.BRONZE), "and strikes harder: %s" % [dummy.got])
	dummy.queue_free()
	player.bag.clear()
	player.gain("salve")
	player.health = 30.0
	player.fighting.wounds = 70.0
	player.fighting.bandage()
	check(player.fighting.wounds == 0.0 and player.health > 55.0 and not player.has("salve"), "salve: wounds %.0f, health %.0f" % [player.fighting.wounds, player.health])
	player.gain("draught")
	player.heat = 80.0
	player.drink()
	check(player.heat == 0.0 and player.heart > 200.0 and not player.has("draught"), "a draught cools at once")
	game.crafting.put("campfire", player.position + Vector3(1.5, 0, 0), 0.0)
	give({"venison": 2, "mushroom": 4})
	check(game.crafting.can_make(recipe("stew")) != "", "no stew without a pot: " + game.crafting.can_make(recipe("stew")))
	player.gain("pot")
	game.crafting.make(recipe("stew"))
	player.food = 20.0
	player.warmth = 40.0
	player.eat("stew")
	check(player.food > 70.0 and player.warmth > 60.0 and player.has("pot"), "stew fills and warms: food %.0f, warmth %.0f" % [player.food, player.warmth])


## The heat of the days themselves, over a year of the game's weather: which islands are hot, and when.
func warm() -> void:
	for land: Dictionary in Graph.LANDS:
		var at: Vector2 = land.about
		for site: Dictionary in game.world.sites():
			if site.id == land.site:
				at = Vector2(site.place.x, site.place.z)
		var most := -INF
		var full := 0
		var light := 0
		for day in 60:
			var here: Dictionary = game.sky.weather_at(at.x, at.y, day * 24.0 + 14.0)
			var sun: float = 1.0 - 0.8 * here.cover
			var felt := Clothes.heat(here.temperature, sun, 0.0, here.wind.length(), 0.0, 0.0, false)
			most = maxf(most, felt)
			full += int(felt > Clothes.HOT)
			light += int(felt - Clothes.LIGHT > Clothes.HOT)
		var hot: bool = land.key == "dry" or land.key == "tropics"
		check((full >= 15) == hot and light < full * 0.5 + 1, "%s at two in the afternoon: at most %.0f degrees felt in the sun, too hot on %d days of 60, on %d in light clothes" % [land.key, most, full, light])


func heat() -> void:
	var player: Player = game.player
	var spot: Vector3 = game.stations.all.furnace.at + Vector3(6, 0, 0)
	# The help of a draught drunk before would hide fatigue and cold.
	player.heart = 0.0
	stand(spot)
	game.sky.hours = 36.0
	game.sky.settle(spot)
	game.sky.forced = {wind = Vector2(2, 0), rain = 0.0, cover = 0.1, layer = 0.0, fog = 0.0, temperature = 34.0}
	await wait(1.0)
	var rise := {}
	for wears: Array in [["bare", {}], ["light", {"light_clothes": 1}], ["wet", {}]]:
		player.bag.clear()
		give(wears[1])
		player.heat = 40.0
		player.soaked = 1.0 if wears[0] == "wet" else 0.0
		await wait(4.0)
		rise[wears[0]] = (player.heat - 40.0) / 4.0
	player.soaked = 0.0
	check(rise.bare > 0.2 and rise.light < rise.bare * 0.5 and rise.wet < rise.light, "at 34 degrees in the sun the heat grows by %.2f a second, in light clothes %.2f, wet %.2f" % [rise.bare, rise.light, rise.wet])
	player.bag.clear()
	player.heat = 99.8
	player.health = 90.0
	player.stamina = 100.0
	await wait(4.0)
	check(player.health < 89.5 and player.stamina < 95.0, "then it hurts: health %.1f, strength %.0f" % [player.health, player.stamina])
	await picture("hot")
	game.sky.forced = {}


func cold() -> void:
	var player: Player = game.player
	var spot: Vector3 = game.stations.all.ice_workshop.at + Vector3(8, 0, 0)
	player.heart = 0.0
	stand(spot)
	game.sky.hours = 46.0
	game.sky.settle(spot)
	game.sky.forced = {wind = Vector2(7, 0), rain = 0.0, cover = 0.3, layer = 0.0, fog = 0.0, temperature = -12.0}
	await wait(1.0)
	var felt := {}
	for wears: Dictionary in [{}, {"coat": 1}, {"bear_coat": 1}, {"bear_coat": 1, "lamp": 1}]:
		player.bag.clear()
		give(wears)
		player.health = 100.0
		player.soaked = 0.0
		await wait(0.3)
		felt[" ".join(wears.keys())] = player.felt
	check(felt[""] < felt.coat and felt.coat < felt.bear_coat - 5.0 and felt.bear_coat < felt["bear_coat lamp"] - 5.0, "a night of -12 degrees feels like %s" % [felt])
	await picture("lamp")
	check(Clothes.grip(player, true) < 0.6 and Clothes.grip(player, false) == 1.0, "one slips on ice")
	player.gain("crampons")
	check(Clothes.grip(player, true) == 1.0, "and not in ice claws")
	game.sky.forced = {}


## A tarred hull and a storm sail beside plain ones, in the same sea and wind.
func boats() -> void:
	var player: Player = game.player
	var harm := []
	var torn := []
	for better: bool in [false, true]:
		var boat := afloat("karve", 22.0, offing())
		player.board(boat)
		if better:
			await wait(0.3)
			player.bag.clear()
			for key: String in ["tar_hull", "storm_sail"]:
				give(recipe(key).needs)
				check(game.crafting.can_make(recipe(key)) == "", key + ": " + game.crafting.can_make(recipe(key)))
				game.crafting.make(recipe(key))
			check(boat.fits.size() == 2 and game.crafting.can_make(recipe("tar_hull")) != "", "each once: %s" % [boat.fits.keys()])
		boat.sail = 1.0
		await wait(12.0)
		harm.append(boat.hull)
		torn.append(boat.tear)
		if better:
			player.gain("cloth")
			player.gain("stick")
			player.gain("dye")
			game.crafting.make(recipe("pennant"))
			boat.sail = 1.0
			await picture("storm_boat")
			player.leave()
			blow(6.0, 0.0)
			game.sky.hours = 34.0
			stand(boat.global_position + Vector3(9, 0, 5))
			player.position.y = -1.42
			look_at_point(boat.global_position + Vector3(0, 1.5, 0))
			await wait(1.0)
			await picture("fitted_boat")
			stand(game._beach)
			for kind: String in game.stations.all:
				game.stations.all[kind].known = true
			game.hud.open_map(true)
			await picture("map")
			game.hud.open_map(false)
		gone(boat)
	check(harm[0] > harm[1] * 1.8, "12 s of a steep sea cost %.2f %% of a plain hull, %.2f %% of a tarred one" % [harm[0] * 100.0, harm[1] * 100.0])
	check(torn[0] > 0.03 and torn[1] < 0.02, "a plain sail is %.0f %% torn, a storm sail %.0f %%" % [torn[0] * 100.0, torn[1] * 100.0])
	check(Seaworthy.tearing("karve", 1.0, 32.0, true) > 0.0, "no sail stands everything")
	game.sky.forced = {}


## The game ends while a thread shapes a station: the program must end too, with this as its last part.
func leave() -> void:
	game.stations._making = ""
	game.stations._build("furnace")
	check(not WorkerThreadPool.is_task_completed(game.stations._task), "the game ends in the middle of the work")


func kept_all() -> void:
	var player: Player = game.player
	var s: Dictionary = game.stations.all.kiln
	s.whole = true
	s.known = true
	game.stations.fill("kiln", recipe("tar"), 6)
	s.done = game.sky.hours + 1.5
	var boat: Boat = game.crafting.launch("karve", 1, offing(), 0.0)
	Fitting.fit(boat, "tar_hull")
	Fitting.fit(boat, "pennant")
	player.gain("amber")
	player.gain("amber", -1)
	player.heat = 33.0
	check(Saving.write(game), "the game was saved")
	s.whole = false
	s.load = {}
	player.known.clear()
	player.heat = 0.0
	gone(boat)
	check(Saving.read(game), "and read back")
	s = game.stations.all.kiln
	check(s.whole and s.known and s.load == {key = "tar", count = 6} and game.stations.at_work(s), "the kiln with its load: %s" % [s.load])
	check(game.crafting.boats[-1].fits.keys() == ["tar_hull", "pennant"], "the boat with what improves it")
	check(player.known.has("amber") and absf(player.heat - 33.0) < 1.0, "what was held once, and the heat")
