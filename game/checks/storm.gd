## Sits through storms: their signs, the castaway in the open, houses weak and strong, fires, boats
## and anchors, and fog. The weather is forced where it says so.
##
## Run with `-- --new --script=res://checks/storm.gd`; `--pictures=FOLDER` shows them.
extends "res://checks/play.gd"

var storm: Storm
var building: Building
## From the sea to the land at the first beach.
var inland := Vector3.ZERO

const HUT := [["floor", 0, 0, 0, 0], ["floor", 0, 0, 1, 0], ["wall", 0, 0, 0, 0], ["wall", 0, 0, 0, 1], ["wattle", 0, 0, 1, 1], ["wall", 1, 0, 0, 1],
	["window", 1, 0, 1, 1], ["doorway", 0, 0, 2, 0], ["roof", 0, 2, 1, 0], ["roof", 0, 2, 0, 2],
	["gable", 0, 2, 0, 1], ["gable", 0, 2, 1, 3], ["gable", 1, 2, 0, 1], ["gable", 1, 2, 1, 3]]
## Two storeys of log walls with a stair, under a roof with gables.
const TALL := [["floor", 0, 0, 0, 0], ["floor", 0, 0, 1, 0], ["wall", 0, 0, 0, 0], ["wall", 0, 0, 0, 1], ["wall", 0, 0, 1, 1], ["wall", 1, 0, 0, 1],
	["wall", 1, 0, 1, 1], ["doorway", 0, 0, 2, 0], ["floor", 0, 2, 0, 0], ["floor", 0, 2, 1, 0], ["wall", 0, 2, 0, 0], ["wall", 0, 2, 0, 1], ["wall", 0, 2, 1, 1],
	["window", 1, 2, 0, 1], ["wall", 1, 2, 1, 1], ["window", 0, 2, 2, 0], ["roof", 0, 4, 1, 0], ["roof", 0, 4, 0, 2],
	["gable", 0, 4, 0, 1], ["gable", 0, 4, 1, 3], ["gable", 1, 4, 0, 1], ["gable", 1, 4, 1, 3]]
## A roof on bare posts, and a floor that hangs out from the top of a frame.
const SHED := [["floor", 0, 0, 0, 0], ["frame", 0, 0, 0, 0], ["frame", 0, 0, 1, 0], ["roof", 0, 2, 0, 0]]
const PERCH := [["floor", 0, 0, 0, 0], ["frame", 0, 0, 0, 0], ["floor", 0, 2, 0, 0], ["floor", 1, 2, 0, 0], ["floor", 2, 2, 0, 0]]


func _init() -> void:
	called = "storm"
	parts = ["rules", "signs", "open", "houses", "camp", "sails", "hulls", "anchors", "mist", "seam", "kept"]


func run(main: Node) -> void:
	storm = main.storm
	building = main.crafting.building
	game = main
	inland = ((main._beach - water()) * Vector3(1, 0, 1)).normalized()
	await super(main)


## Wind from the sea at so many m/s, with the rain of a storm.
func blow(wind: float, rain := 9.0, fog := 0.0) -> void:
	game.sky.forced = {wind = Vector2(inland.x, inland.z) * wind, rain = rain, cover = 1.0 if rain > 0.0 else 0.5, layer = 1.0 if rain > 0.0 else 0.2, fog = fog, temperature = 13.0}


## Lets hours pass quickly, step by step.
func hours(count: float) -> void:
	for k in ceili(count * 2.0):
		game.sky.hours += 0.5
		await get_tree().process_frame
		await get_tree().process_frame


func raise(plan: Array, at: Vector3) -> Dictionary:
	at.y = game.world.height(at.x, at.z) + 0.3
	var frame := Transform3D(Basis(Vector3.UP, atan2(inland.x, inland.z)), at)
	for k in plan.size():
		var p: Array = plan[k]
		building.place(p[0], {house = -1 if k == 0 else building.houses.size() - 1, cell = Vector3i(p[1], p[2], p[3]), turn = p[4], at = frame})
	return building.houses[-1]


func worst(house: Dictionary) -> float:
	return house.pieces.values().reduce(func(m: float, p: Dictionary) -> float: return maxf(m, p.wear), 0.0)


func rules() -> void:
	check(Wear.load_of(40.0, "wall", false, false) == Wear.load_of(30.0, "wall", false, false), "a hurricane loads no more than %.0f m/s" % Wear.FULL)
	check(Wear.hold("wall", 1.0, 4) > Wear.hold("wall", 1.0, 1) * 3.0, "neighbours make a wall far firmer")
	check(Wear.lee(0.4, 0.0) > 0.6 and Wear.lee(0.0, 0.8) > 0.5 and Wear.lee(0.0, 0.0) == 0.0, "a hill and a wood keep the wind off")
	for plan: Array in [[HUT, "hut"], [TALL, "house of two storeys"]]:
		var house := raise(plan[0], game._beach + inland * 6.0)
		var weakest := INF
		var which := ""
		for piece: Dictionary in house.pieces.values():
			var facts := building.bearing(piece)
			var spare: float = facts.hold / Wear.load_of(99.0, piece.kind, facts.low, facts.open)
			if spare < weakest:
				weakest = spare
				which = piece.kind
		check(house.pieces.size() == plan[0].size() and weakest >= 1.0, "every piece of the %s stands the hardest wind, the %s with %.0f %% to spare" % [plan[1], which, weakest * 100.0 - 100.0])
		clear()


func clear() -> void:
	while not building.houses.is_empty():
		building.remove(building.houses[0].pieces.values()[0])


## The first storm of this world that comes to the first beach, and what announces it.
func signs() -> void:
	var player: Player = game.player
	stand(game._beach)
	var first := []
	var at := 0.0
	for k in range(17, 24 * 40):
		var wind: float = game.sky.weather.at(player.position.x, player.position.z, k * 0.5).wind.length()
		if Storm.strength(wind) > 0.3 and (first.is_empty() or k * 0.5 > first[-1] + 12.0):
			first.append(k * 0.5)
	print("      storms reach the beach after %s h" % [first])
	# One that comes by day, for the pictures.
	for h: float in first:
		if at == 0.0 and fposmod(h, 24.0) > 9.0 and fposmod(h, 24.0) < 19.0:
			at = h
	storm.forget()
	game.sky.hours = at - 9.0
	game.sky.settle(player.position)
	game.landscape.sea.blow(game.sky.wind, 4000.0)
	await wait(1.2)
	var before: float = game.landscape.sea.significant_height()
	check(storm.coming >= Storm.AHEAD and not game.landscape.sounds.hushed, "nothing tells of it nine hours before")
	player.yaw = atan2(inland.x, inland.z) + 0.5
	await picture("before")
	game.sky.hours = at - 2.0
	await wait(1.3)
	check(storm.coming < Storm.AHEAD and game.landscape.sounds.hushed, "two hours before, the birds are silent")
	check("storm is coming" in game.hud._message.text, "and one is told: %s" % game.hud._message.text)
	game.landscape.sea.blow(storm.sea_wind(), 600.0)
	var swell: float = game.landscape.sea.significant_height()
	check(swell > before, "the swell grows from %.1f to %.1f m" % [before, swell])
	await picture("signs")
	game.sky.hours = at + 0.05
	await wait(1.3)
	game.landscape.sea.blow(game.sky.wind, 2000.0)
	check(storm.force > 0.3, "then it is here, with %.0f m/s" % game.sky.wind.length())
	await picture("storm")


func open() -> void:
	var player: Player = game.player
	player.bag.clear()
	blow(23.0)
	game.sky.hours = 34.0
	stand(game._beach + inland * 3.0)
	await wait(1.2)
	for value: String in ["health", "warmth", "stamina"]:
		player.set(value, 100.0)
	player.soaked = 0.0
	game.sky.speed = 10.0
	await wait(9.0)
	var cold := player.warmth
	check(cold < 60.0 and player.soaked > 0.9, "90 s in the open: warmth %.0f, soaked %.0f %%, feels like %.0f °C" % [cold, player.soaked * 100.0, player.felt])
	var hut := raise(HUT, game._beach + inland * 6.0)
	player.position = hut.frame * Vector3(0, 0, 1)
	player.warmth = 60.0
	player.soaked = 0.0
	player.fighting.rest(1.0)
	await wait(5.0)
	check(player.warmth > cold and player.soaked < 0.05, "50 s in a hut: warmth %.0f, soaked %.0f %%, feels like %.0f °C" % [player.warmth, player.soaked * 100.0, player.felt])
	clear()
	game.sky.speed = 1.0
	var paces := []
	for way: float in [0.0, PI]:
		stand(game._beach + inland * 3.0)
		player.stamina = 100.0
		player.fighting.rest(1.0)
		storm._gust = 99.0
		player.yaw = atan2(inland.x, inland.z) + way
		var from := player.position
		Input.action_press("forward")
		await wait(2.5)
		Input.action_release("forward")
		paces.append([player.position.distance_to(from) / 2.5, player.stamina])
		await wait(0.3)
	check(paces[0][0] < paces[1][0] * 0.75 and paces[0][1] < 95.0 and paces[1][1] > 98.0, "against the wind %.1f m/s and stamina %.0f, before it %.1f m/s and %.0f" % [paces[0][0], paces[0][1], paces[1][0], paces[1][1]])
	stand(game._beach)
	blow(26.0)
	await wait(1.2)
	player.fighting.rest(1.0)
	storm._gust = 0.1
	await wait(0.2)
	check(player.fighting.stun > 0.0, "a gust makes one stagger")
	game.sky.forced = {}


func houses() -> void:
	var player: Player = game.player
	var side := inland.cross(Vector3.UP)
	stand(game._beach - side * 3.0 - inland * 3.5)
	storm.forget()
	blow(0.0)
	await wait(0.2)
	var strong: Array[Dictionary] = [raise(HUT, game._beach + inland * 7.0), raise(TALL, game._beach + inland * 7.0 + side * 8.0)]
	var weak: Array[Dictionary] = [raise(SHED, game._beach + side * 1.0 + inland), raise(PERCH, game._beach - side * 7.0 + inland)]
	var counts := weak.map(func(h: Dictionary) -> int: return h.pieces.size())
	blow(21.0)
	await hours(2.0)
	check(weak.all(func(h: Dictionary) -> bool: return worst(h) > 0.1 and worst(h) < 1.0), "two hours of a usual storm show on the weak: %.2f, %.2f" % [worst(weak[0]), worst(weak[1])])
	check(weak[0].pieces.size() == counts[0] and weak[1].pieces.size() == counts[1], "but nothing has come down yet")
	check(strong.all(func(h: Dictionary) -> bool: return worst(h) == 0.0), "the strong ones are whole")
	player.fighting.rest(1.0)
	for k in 2:
		look_at_point(weak[k].frame * Vector3(k * 1.0, 1.9, 0))
		storm._gust = 99.0
		await wait(0.4)
		await picture("damaged_%d" % k)
	await hours(5.0)
	check(weak.any(func(h: Dictionary) -> bool: return h.pieces.size() < counts[weak.find(h)]), "seven hours take pieces of them down: %d of %d, %d of %d stand" % [weak[0].pieces.size(), counts[0], weak[1].pieces.size(), counts[1]])
	await wait(1.5)
	await picture("fallen")
	blow(38.0)
	await hours(24.0)
	check(strong.all(func(h: Dictionary) -> bool: return worst(h) == 0.0) and strong[0].pieces.size() == HUT.size() and strong[1].pieces.size() == TALL.size(), "a day at 38 m/s leaves hut and house whole")
	stand(strong[0].frame * Vector3(-3.0, 0, 8.5))
	look_at_point(strong[0].frame * Vector3(0, 1.6, 0))
	await wait(0.3)
	await picture("stands")
	blow(0.0, 0.0)
	var piece: Dictionary = strong[0].pieces.values().filter(func(p: Dictionary) -> bool: return p.kind == "wall" and p.cell.z == 0 and p.turn == 0)[0]
	building.set_wear(piece, 0.6)
	var top: Dictionary = strong[0].pieces.values().filter(func(p: Dictionary) -> bool: return p.kind == "roof" and p.turn == 2)[0]
	building.set_wear(top, 0.6)
	player.bag.clear()
	stand(piece.at.origin + (piece.at.origin - strong[0].frame * Vector3(0, 0, 1)).normalized() * 2.0)
	look_at_point(piece.at * Vector3(0, 1.2, 0))
	var mend := Mending.offer(player)
	check("log wall, 60 %" in mend.get("text", "") and not mend.has("act"), "a worn wall can be mended, with something in the bag: %s" % mend.get("text", ""))
	await wait(0.3)
	await picture("mend")
	player.gain("stick", 5)
	for k in 2:
		Mending.offer(player).act.call()
	check(piece.wear == 0.0 and player.bag.stick == 3 and Mending.offer(player).is_empty(), "two sticks and two strokes do it")
	building.set_wear(top, 0.0)
	clear()


func camp() -> void:
	var player: Player = game.player
	var crafting: Crafting = game.crafting
	blow(0.0, 0.0)
	storm.forget()
	stand(game._beach + inland * 3.0)
	await wait(0.2)
	var fire := crafting.put("campfire", game._beach + inland * 5.0, 0.0)
	var hut := raise(HUT, game._beach + inland * 9.0)
	var inside := crafting.put("campfire", hut.frame * Vector3(0, 0, 1), 0.0)
	var lean := crafting.put("shelter", game._beach + inland.cross(Vector3.UP) * 6.0, atan2(inland.x, inland.z))
	blow(24.0)
	game.sky.hours += 0.1
	await wait(0.3)
	check(fire.fuel == 0.0 and fire.wet > 5.0 and inside.fuel > 5.0, "the storm puts out the fire in the open, not the one under a roof")
	check(not crafting.offer(fire).has("act"), "it cannot be lit now: %s" % crafting.offer(fire).text)
	await hours(3.0)
	stand(lean.node.global_position - inland * 4.0 + inland.cross(Vector3.UP) * 2.5)
	look_at_point(lean.node.global_position + Vector3(0, 0.9, 0))
	await wait(0.4)
	await picture("lean_to")
	check(lean.get("wear", 0.0) > 0.02 and lean.wear < 1.0, "the lean-to suffers: %.2f" % lean.get("wear", 0.0))
	blow(4.0, 0.0)
	await wait(0.2)
	crafting.offer(fire).act.call()
	check(fire.fuel > 5.0 and fire.wet == 0.0, "after the storm it is lit again, with what it still held: %.1f h" % fire.fuel)
	player.bag.clear()
	player.gain("fibre", 8)
	stand(lean.node.global_position + Vector3(1.0, 0, 1.0))
	while Mending.offer(player).has("act"):
		Mending.offer(player).act.call()
	check(lean.wear < 0.05, "fibre mends the lean-to")
	blow(28.0)
	await hours(12.0)
	check(not lean in crafting.places, "twelve hours of a hard one take it")
	for p in crafting.places.duplicate():
		crafting.take_away(p)
	clear()


## Deep water off the first beach.
func offing(depth := 15.0) -> Vector3:
	for reach in range(40, 3000, 20):
		var out: Vector3 = game._beach - inland * reach
		if game.landscape.depth(out.x, out.z) > depth:
			return Vector3(out.x, 0.3, out.z)
	return Vector3.INF


## A boat across the wind on open water, with the sea of some wind.
func afloat(kind: String, wind: float, at: Vector3) -> Boat:
	blow(wind, 0.0 if wind < 14.0 else 9.0)
	game.landscape.sea.blow(game.sky.forced.wind, 4000.0)
	var boat: Boat = game.crafting.launch(kind, 1, at, atan2(-inland.x, -inland.z) + PI * 0.5)
	return boat


func gone(boat: Boat) -> void:
	if game.player.boat == boat:
		game.player.leave()
	game.crafting.boats.erase(boat)
	boat.queue_free()


func sails() -> void:
	var player: Player = game.player
	for run: Array in [[9.0, 1.0, false], [20.0, 1.0, true], [20.0, 0.4, false]]:
		var boat := afloat("karve", run[0], offing())
		player.board(boat)
		boat.sail = run[1]
		await wait(14.0)
		check((boat.tear > 0.03) == run[2], "%.0f %% of sail in %.0f m/s for 14 s: %.0f %% torn" % [run[1] * 100.0, run[0], boat.tear * 100.0])
		if run[2]:
			boat.tear = 0.5
			boat.global_transform = Transform3D(Basis(Vector3.UP, boat.global_rotation.y), boat.global_position)
			await wait(0.4)
			await picture("torn")
			player.bag.clear()
			player.gain("cloth", 2)
			Mending.offer(player).act.call()
			check(boat.tear < 0.03 and player.bag.cloth == 1, "a cloth mends half a sail, aboard")
		gone(boat)


func hulls() -> void:
	var player: Player = game.player
	check(Seaworthy.pounding("karve", 1.2, 1.0, false) == 0.0, "a fair sea harms no hull")
	check(Seaworthy.grounding(4.0, 1.0) > 0.3 and Seaworthy.grounding(4.0, 0.05) < 0.05, "rock opens it at 4 m/s, sand does not")
	var harm := []
	for held: bool in [false, true]:
		var boat := afloat("karve", 22.0, offing())
		player.board(boat)
		if held:
			boat.stone = true
			Seaworthy.turn_anchor(player)
		else:
			boat.sail = 0.5
		await wait(12.0)
		harm.append(boat.hull)
		if held:
			await picture("anchored")
		gone(boat)
	print("      sea of %.1f m" % game.landscape.sea.significant_height())
	check(harm[0] > harm[1] * 1.8 and harm[0] > 0.003 and harm[0] < 0.15, "12 s of a steep sea cost %.1f %% of the hull under sail, %.1f %% at anchor" % [harm[0] * 100.0, harm[1] * 100.0])
	for kind: String in Boat.KINDS:
		var boat := afloat(kind, 8.0, offing())
		player.board(boat)
		boat.hull = 1.0
		boat.bilge = 0.0 if kind == "raft" else 1e6
		await wait(9.0)
		check(boat.global_position.y > -1.6 and boat.global_basis.y.y > 0.5, "a wrecked %s stays at the surface: at %.2f m with %.0f kg of water" % [kind, boat.global_position.y, boat.bilge])
		boat.bilge = 0.0
		player.bag.clear()
		player.gain("stick", 12)
		player.gain("rope", 4)
		while Mending.offer(player).has("act"):
			Mending.offer(player).act.call()
		check(boat.hull == 0.0 and not player.has("rope"), "four strokes make the %s whole" % kind)
		gone(boat)


func anchors() -> void:
	var player: Player = game.player
	player.bag.clear()
	var lost: Array[float] = []
	for held: bool in [false, true]:
		var at := offing(5.0)
		var boat := afloat("karve", 18.0, at)
		player.board(boat)
		if held:
			Seaworthy.turn_anchor(player)
			check(boat.anchor == null, "no anchor without a stone")
			for item: Array in [["stone", 6], ["rope", 3]]:
				player.gain(item[0], item[1])
			game.crafting.make(recipe("anchor"))
			Seaworthy.turn_anchor(player)
			check(boat.anchor != null and boat.stone and not player.has("anchor"), "the anchor is cast")
		player.leave()
		player.position = game._beach
		await wait(16.0)
		lost.append(Vector2(boat.global_position.x - at.x, boat.global_position.z - at.z).length())
		if held:
			await wait(6.0)
			var speed := Vector2(boat.linear_velocity.x, boat.linear_velocity.z).length()
			check(lost[1] < 18.0 and speed < 2.5, "lies to it, %.1f m off" % lost[1])
			player.board(boat)
			Seaworthy.turn_anchor(player)
			check(boat.anchor == null, "and weighs it")
		gone(boat)
	check(lost[0] > 4.0, "adrift she is blown %.0f m in 16 s" % lost[0])


func mist() -> void:
	var player: Player = game.player
	blow(1.0, 0.0)
	game.sky.hours = 34.0
	stand(game._beach)
	player.yaw = atan2(inland.x, inland.z) + 0.6
	await wait(0.5)
	var known: Vector3 = game.hud._known
	await picture("clear")
	blow(1.0, 0.0, 1.0)
	await wait(0.3)
	stand(game._beach + inland * 30.0)
	await wait(0.3)
	check(known.distance_to(game.hud._known) < 1.0, "in fog the map knows only where one was")
	stand(game._beach)
	player.yaw = atan2(inland.x, inland.z) + 0.6
	await picture("fog")
	blow(1.0, 0.0)
	await wait(0.3)
	check(game.hud._known.distance_to(player.position) < 1.0, "and learns it again after")


## Wind, rain and the sea are the same on both sides of the seam of the map.
func seam() -> void:
	game.sky.forced = {}
	var half := EmbrumeWorld.size().x * 0.5
	var most := 0.0
	var strongest := 0.0
	for k in 400:
		var row := -5200.0 + 26.0 * k
		var west: Dictionary = game.sky.weather_at(half - 0.5, row, k * 7.3)
		var east: Dictionary = game.sky.weather_at(0.5 - half, row, k * 7.3)
		most = maxf(most, west.wind.distance_to(east.wind) + absf(west.rain - east.rain) + absf(west.temperature - east.temperature))
		strongest = maxf(strongest, west.wind.length())
	check(most < 0.1, "the weather goes on across the seam: at most %.3f apart, in winds up to %.0f m/s" % [most, strongest])
	var force := []
	for x: float in [half - 2.0, 2.0 - half]:
		blow(24.0)
		game.player.position = Vector3(x, -1.42, -4700.0)
		await wait(2.0)
		force.append(storm.force)
		check(storm.lee < 0.05, "no shelter at sea, at x = %.0f" % x)
	check(force[0] > 0.3 and absf(force[0] - force[1]) < 0.05, "a storm is as strong on both sides: %s" % [force])
	await _moored_at_the_seam(half)


## An anchored boat lies still when it changes side, and when it is read back with its anchor on the other.
func _moored_at_the_seam(half: float) -> void:
	blow(5.0, 0.0)
	game.landscape.sea.blow(game.sky.forced.wind, 4000.0)
	clear()
	for thing: Dictionary in game.crafting.places.duplicate():
		game.crafting.take_away(thing)
	var player: Player = game.player
	player.position = Vector3(half - 12.0, -1.42, -4700.0)
	var boat := _anchored(half)
	await wait(3.0)
	await _lies(boat, "before the seam")
	player.position = Vector3(12.0 - half, -1.42, -4700.0)
	await wait(0.3)
	check(boat.global_position.x < 0.0, "from the other side, the boat is at x = %.0f" % boat.global_position.x)
	await _lies(boat, "past the seam")
	gone(boat)
	# A new boat: the first one has drifted to the side of her anchor by now.
	player.position = Vector3(half - 12.0, -1.42, -4700.0)
	await wait(0.3)
	boat = _anchored(half)
	await wait(0.3)
	check(_apart(boat), "the boat is at x = %.0f, her anchor at %.0f" % [Crossing.true_place(boat.global_position).x, Crossing.true_place(boat.anchor).x])
	check(Saving.write(game), "saved so")
	gone(boat)
	check(Saving.read(game), "and read back")
	boat = game.crafting.boats[-1]
	check(_apart(boat) and absf(boat.global_position.x - boat.anchor.x) > half, "still on two sides: x = %.0f and %.0f" % [boat.global_position.x, boat.anchor.x])
	await _lies(boat, "read back")
	gone(boat)


## A boat west of the seam whose anchor lies east of it.
func _anchored(half: float) -> Boat:
	var boat: Boat = game.crafting.launch("karve", 1, Vector3(half - 3.0, 0.3, -4700.0), 0.0)
	boat.stone = true
	boat.drop(Vector3(half + 1.0, -9.0, -4700.0))
	return boat


## Whether the seam lies between a boat and her anchor, which are close to each other.
func _apart(boat: Boat) -> bool:
	var x := EmbrumeWorld.wrap(boat.global_position.x)
	var there := EmbrumeWorld.wrap(boat.anchor.x)
	return x * there < 0.0 and absf(x) > 1000.0 and absf(EmbrumeWorld.gap(x, there)) < 20.0


func _lies(boat: Boat, when: String) -> void:
	var from := Crossing.true_place(boat.global_position)
	var fastest := 0.0
	for k in 50:
		await wait(0.1)
		fastest = maxf(fastest, Vector2(boat.linear_velocity.x, boat.linear_velocity.z).length())
	var now := Crossing.nearest(boat.global_position, from)
	var rope := boat._rode.global_basis.y.length()
	var off := absf(EmbrumeWorld.gap(boat.anchor.x, now.x))
	check(now.distance_to(from) < 8.0 and fastest < 2.0 and rope < 40.0 and off < 25.0, "%s she lies still: %.1f m in 5 s, %.1f m/s at most, on %.0f m of rope, %.0f m from her anchor" % [when, now.distance_to(from), fastest, rope, off])


func kept() -> void:
	blow(0.0, 0.0)
	storm.forget()
	var house := raise(HUT, game._beach + inland * 7.0)
	building.set_wear(house.pieces.values()[4], 0.4)
	var worn := raise(HUT, game._beach + inland * 1.5)
	for piece: Dictionary in worn.pieces.values():
		building.set_wear(piece, 0.0 if piece.kind == "floor" else fposmod(hash(piece.name) * 0.137, 0.9))
	stand(worn.frame * Vector3(-3.2, 0, 5.5))
	look_at_point(worn.frame * Vector3(0, 1.7, 0))
	await wait(0.4)
	await picture("worn_hut")
	building.remove(worn.pieces.values()[0])
	while building.houses.size() > 1:
		building.remove(worn.pieces.values()[0])
	var fire: Dictionary = game.crafting.put("campfire", game._beach + inland * 4.0, 0.0, {fuel = 0.0, wet = 6.0})
	var boat: Boat = game.crafting.launch("karve", 1, offing(), 0.0)
	boat.hull = 0.3
	boat.tear = 0.2
	boat.stone = true
	boat.drop(boat.global_position + Vector3(3, -9, 0))
	check(Saving.write(game), "the game was saved")
	clear()
	game.crafting.take_away(fire)
	gone(boat)
	check(Saving.read(game), "and read back")
	var again: Boat = game.crafting.boats[-1]
	check(absf(again.hull - 0.3) < 0.01 and absf(again.tear - 0.2) < 0.01 and again.stone and again.anchor != null, "the boat with its harm and its anchor")
	check(absf(worst(building.houses[-1]) - 0.4) < 0.01 and game.crafting.places[-1].wet == 6.0, "the worn piece, and the fire that was put out")
