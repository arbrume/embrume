## The black bears of the first island. They live off what they find and are drawn by the smell of
## food, not by the castaway: they come carefully, eat, warn first, and strike only when cornered,
## surprised close by, or kept from food they have. Noise, fire and blows drive them off.
class_name Bears
extends Node3D

signal said(text: String)

## How many live here, and how far from the first beach, in meters.
const COUNT := 2
const NEAR := 150.0
const FAR := 420.0
## Days until another takes the place of a dead one.
const REGROW := 8.0
## How far food smells in still air, in meters: `RAW` for a kilogram, more with the root of the weight.
const RAW := 34.0
const COOKED := 22.0
const CARCASS := 110.0
const KITCHEN := 90.0
## Hours that the smell of cooking lasts.
const LASTS := 2.0
## No bear goes closer than this to flames.
const FLAMES := 4.5
const HEALTH := 130.0
## Points of health that a blow with the paw costs.
const BLOW := 24.0
const GROUP := "struck"
## Creatures with a mind of their own that have an `offer` too.
const OFFERS := "offers"

var landscape: Landscape
var sky: Sky3D
var player: Player
var crafting: Crafting
var herds: Herds
## What each bear is and does, apart from its drawing: `at`, `yaw`, `speed`, `mood`, `aim`, `home`, `health`,
## `hunger` and `fear` from 0 to 1, `temper` (seconds that it puts up with somebody), `food` it goes for.
var bears: Array[Dictionary] = []
## Hour at which a bear died, by its number; what other creatures left is kept here by name.
var killed := {}

var _land := {}
var _kitchens: Array[Dictionary] = []
var _beach := Vector3.INF
var _voices := {}


func setup(land: Landscape, air: Sky3D, who: Player, camp: Crafting, prey: Herds, beach: Vector3) -> void:
	landscape = land
	sky = air
	player = who
	crafting = camp
	herds = prey
	_beach = beach
	for sound: String in ["huff", "growl", "roar"]:
		_voices[sound] = load("res://sounds/bear_%s.wav" % sound)
	crafting.cooked.connect(func(at: Vector3) -> void:
		_kitchens.append({at = at, until = sky.hours + LASTS}))


## Land that can be walked from the first beach, in cells of 16 m.
func _island() -> Dictionary:
	if _land.is_empty():
		var open: Array[Vector2i] = [Vector2i(roundi(_beach.x / 16.0), roundi(_beach.z / 16.0))]
		_land[open[0]] = true
		var next := 0
		while next < open.size():
			var cell := open[next]
			next += 1
			for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var to := cell + step
				var x := to.x * 16.0
				var z := to.y * 16.0
				if not _land.has(to) and Vector2(x - _beach.x, z - _beach.z).length() < FAR + 60.0 and herds._walkable(x, z):
					_land[to] = true
					open.append(to)
	return _land


## Where a bear lives: always the same place for its number, far from the others.
func home(which: int) -> Vector3:
	var best := _beach
	var score := -INF
	var other := home(which - 1) * Vector3(1, 0, 1) if which > 0 else Vector3.ZERO
	for cell: Vector2i in _island():
		var at := Vector3(cell.x * 16.0, 0, cell.y * 16.0)
		var off := Vector2(at.x - _beach.x, at.z - _beach.z).length()
		if off < NEAR or off > FAR:
			continue
		var worth := minf(landscape.world.trees_near(at.x, at.z, 20.0).size(), 12.0) + 6.0 * float(hash(Vector3i(cell.x, cell.y, 77 + which)) & 0xffff) / 65536.0
		if which > 0:
			worth += minf(at.distance_to(other), 300.0) * 0.05
		if worth > score:
			score = worth
			best = at
	best.y = landscape.world.height(best.x, best.z)
	return best


func populate() -> void:
	for which in COUNT:
		if killed.has(str(which)):
			if sky.hours - killed[str(which)] < REGROW * 24.0:
				continue
			killed.erase(str(which))
		if not bears.any(func(b: Dictionary) -> bool: return b.which == which):
			add(home(which), which)


func add(at: Vector3, which := -1) -> Dictionary:
	at.y = landscape.world.height(at.x, at.z)
	var node := Bear.new()
	add_child(node)
	node.setup("black_bear", landscape.world)
	var voice := AudioStreamPlayer3D.new()
	voice.unit_size = 9.0
	voice.max_distance = 140.0
	voice.position = Vector3(0, 0.8, -0.9)
	node.add_child(voice)
	var one := {
		node = node, voice = voice, which = which, at = at, yaw = randf() * TAU, speed = 0.0, mood = "roam", aim = at, wait = randf_range(1.0, 5.0), home = at,
		health = HEALTH, hunger = randf_range(0.5, 0.9), fear = 0.0, temper = 0.0, food = {}, path = [], known = 0.0, warned = 0, blows = 0, spared = 0.0, late = 0.0, stuck = 0.0,
	}
	node.answer = struck.bind(one)
	node.add_to_group(GROUP)
	node.mover.settle(at, one.yaw)
	node.pose(0.001, at, one.yaw, "roam")
	bears.append(one)
	return one


func follow(delta: float) -> void:
	if bears.size() < COUNT and Engine.get_process_frames() % 300 == 0 and _beach != Vector3.INF and bears.all(func(b: Dictionary) -> bool: return b.which >= 0):
		populate()
	_kitchens = _kitchens.filter(func(k: Dictionary) -> bool: return k.until > sky.hours)
	for one in bears.duplicate():
		_live(one, delta)
		_draw(one, delta)
	_spears()


## Everything about that smells of food: `at`, how far it `reaches`, and the `store` or `prey` it is.
func smells() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var carried := raw_in(player.bag)
	if carried > 0.0 and player.boat == null and not player.swimming:
		out.append({kind = "player", at = player.position, reaches = RAW * sqrt(carried)})
	for p in crafting.places:
		var at: Vector3 = p.node.global_position
		if p.has("store"):
			var raw := raw_in(p.store)
			var done := meals_in(p.store)
			if raw + done > 0.0:
				out.append({kind = "store", at = at, reaches = maxf(RAW * 0.8 * sqrt(raw), COOKED * sqrt(done)), store = p})
	for k in _kitchens:
		out.append({kind = "kitchen", at = k.at, reaches = KITCHEN})
	for d in herds.deer:
		if d.mood == "dead":
			out.append({kind = "prey", at = d.at, reaches = CARCASS, prey = d})
	return out


## Kilograms of raw meat and fish.
static func raw_in(bag: Dictionary) -> float:
	var sum := 0.0
	for key: String in bag:
		if key == "venison" or key == "mussel" or Items.ALL[key].get("sort", "") == "fish":
			sum += Items.ALL[key].mass * bag[key]
	return sum


## Kilograms of anything else that a bear eats.
static func meals_in(bag: Dictionary) -> float:
	var sum := 0.0
	for key: String in bag:
		if Items.ALL[key].has("food") and key != "mussel":
			sum += Items.ALL[key].mass * bag[key]
	return sum


## What draws a bear most from where it is, or nothing. The wind carries a smell further.
func scent(one: Dictionary) -> Dictionary:
	var best := {}
	var most := 1.0
	var blows := Vector3(sky.wind.x, 0, sky.wind.y)
	for s in smells():
		var off: Vector3 = one.at - s.at
		off.y = 0.0
		var away := maxf(off.length(), 1.0)
		var carried := 1.0 + clampf(blows.dot(off / away) * 0.16, -0.5, 1.6)
		var strong: float = s.reaches * carried * (0.5 + one.hunger) / away
		if one.food.get("at", Vector3.INF) == s.at:
			strong *= 1.3
		if s.kind == "store" and s.store.get("shut_for", {}).get(one.which, -INF) > sky.hours:
			continue
		if strong > most:
			most = strong
			best = s
	return best


## Flames that burn closest to a place, as {at, away}. A torch in the hand counts at night.
func flames(at: Vector3) -> Dictionary:
	var best := {away = INF}
	for p in crafting.places:
		if p.get("fuel", 0.0) > 0.0:
			var away: float = p.node.global_position.distance_to(at)
			if away < best.away:
				best = {at = p.node.global_position, away = away}
	if player.has("torch") and player.in_dark() and not player.swimming:
		# It is waved about: worth more than a fire that keeps to its place.
		var away := player.position.distance_to(at) - 3.0
		if away < best.away:
			best = {at = player.position, away = away}
	return best


## A noise in the world, heard up to `reach` meters away: the crash of a tree, a blow of the axe.
func noise(at: Vector3, reach: float) -> void:
	get_tree().call_group(OFFERS, "noise", at, reach)
	for one in bears:
		if one.mood != "dead" and one.at.distance_to(at) < reach:
			_frighten(one, at)


## Whether there is nowhere to run from a place: water, walls or steep ground all round but toward it.
func cornered(one: Dictionary, from: Vector3) -> bool:
	var off: Vector3 = (one.at - from) * Vector3(1, 0, 1)
	var free := 0
	for k in range(-3, 4):
		var way := off.normalized().rotated(Vector3.UP, k * 0.4)
		var good := true
		for reach: float in [2.0, 5.0, 8.0]:
			var p: Vector3 = one.at + way * reach
			good = good and herds._walkable(p.x, p.z)
		if good and _open_way(one.at, one.at + way * 5.0):
			free += 1
	return free == 0


func _open_way(from: Vector3, to: Vector3) -> bool:
	var up := Vector3(0, 0.7, 0)
	return crafting.building.free_way(from + up, to + up) >= 1.0


## Runs from a place, or fights when it cannot.
func _frighten(one: Dictionary, from: Vector3) -> void:
	if cornered(one, from) and player.position.distance_to(one.at) < 9.0:
		_turn_on(one)
		return
	if one.mood != "flee" and one.at.distance_to(player.position) < 60.0:
		_voice(one, "huff")
	one.mood = "flee"
	one.fear = 1.0
	one.food = {}
	one.path = []
	one.node.release()
	_away(one, from)


func _away(one: Dictionary, from: Vector3) -> void:
	var off: Vector3 = (one.at - from) * Vector3(1, 0, 1)
	for tries in 12:
		var way := off.normalized().rotated(Vector3.UP, randf_range(-0.4, 0.4) * (1.0 + tries * 0.5))
		var aim: Vector3 = one.at + way * randf_range(40.0, 70.0)
		if herds._walkable(aim.x, aim.z):
			one.aim = aim
			break
	one.wait = randf_range(5.0, 8.0)


func _turn_on(one: Dictionary) -> void:
	if one.mood != "attack":
		_voice(one, "roar")
		one.blows = 0
	one.mood = "attack"
	one.wait = 9.0
	one.node.release()


func _bluff(one: Dictionary) -> void:
	one.mood = "bluff"
	one.warned += 1
	one.wait = 5.0
	one.node.release()
	_voice(one, "growl")


## A blow of `amount` points from a place.
func struck(amount: float, from: Vector3, one: Dictionary) -> void:
	if one.mood == "dead":
		return
	one.health -= amount
	player.fighting.struck(Bear.ALL[one.node.kind].name, one, HEALTH)
	if one.health <= 0.0:
		one.mood = "dead"
		one.late = 0.0
		one.node.remove_from_group(GROUP)
		one.node.mover.topple(1.0 if (from - one.at).dot(Basis(Vector3.UP, one.yaw).x) < 0.0 else -1.0)
		_voice(one, "growl")
		said.emit("%s down." % Bear.ALL[one.node.kind].name)
		if one.which >= 0:
			killed[str(one.which)] = sky.hours
		return
	one.node.perform("flinch")
	_voice(one, "growl")
	# Struck from close by, one in three strikes back before it leaves.
	if from.distance_to(one.at) < 4.0 and randf() < 0.35 and one.health > HEALTH * 0.4:
		_turn_on(one)
	else:
		_frighten(one, from)


## Spears in the air that meet a bear.
func _spears() -> void:
	for s in herds._spears:
		if s.stuck:
			continue
		for one in bears:
			if one.mood != "dead" and one.node.middle().distance_to(s.at) < one.node.girth() + 0.15:
				var chest: Vector3 = one.node.middle()
				s.stuck = true
				s.at = Vector3(chest.x + 1.0, landscape.world.height(chest.x + 1.0, chest.z) + 0.25, chest.z)
				herds._lay(s)
				one.node.struck(60.0, player.position)
				break


func _voice(one: Dictionary, which: String) -> void:
	one.voice.stream = _voices[which]
	one.voice.pitch_scale = randf_range(0.94, 1.06)
	one.voice.play()


func _live(one: Dictionary, delta: float) -> void:
	if one.mood == "dead":
		return
	var node: Bear = one.node
	var to_player: Vector3 = (player.position - one.at) * Vector3(1, 0, 1)
	var away := to_player.length()
	var reachable: bool = player.boat == null and not player.swimming and absf(player.position.y - one.at.y) < 2.5
	# Bears see worse than deer, and a mouthful of food takes their mind off the rest.
	var alarm: float = herds.notice(one) * (0.45 if one.mood == "eat" else 0.8)
	var before: float = one.known
	one.known = move_toward(one.known, 1.0 if alarm > 1.0 else 0.0, delta * (2.5 if alarm > 1.0 else 0.06))
	one.hunger = minf(one.hunger + delta * maxf(sky.speed, 1.0) / 1500.0, 1.0)
	one.spared -= delta
	one.wait -= delta
	var fire := flames(one.at)
	if fire.away < FLAMES * 0.75 and one.mood != "flee" and one.mood != "attack":
		_frighten(one, fire.at)
	# Somebody who is suddenly there, a few steps away.
	if before < 0.3 and one.known >= 0.3 and away < 4.5 and reachable and one.mood in ["roam", "rest", "eat", "come"]:
		_turn_on(one)
	match one.mood:
		"roam", "rest":
			_roam(one, away)
		"come":
			_come(one, away, reachable, delta)
		"eat":
			_eat(one, away, reachable, delta)
		"alert":
			if one.wait < 0.0:
				one.mood = "roam"
				one.node.release()
				# Without food to come for, it goes out of the way of people.
				if away < 45.0:
					_away(one, player.position)
		"bluff":
			_charge(one, away, reachable)
		"back":
			if one.wait < 0.0 or one.at.distance_to(one.aim) < 2.0:
				one.mood = "roam"
				one.wait = 3.0
		"attack":
			_attack(one, away, reachable)
		"flee":
			if one.wait < 0.0 or one.at.distance_to(one.aim) < 4.0:
				if away < 55.0 and one.known > 0.3:
					_away(one, player.position)
				else:
					one.mood = "roam"
					one.home = one.at if one.which < 0 else one.home
					one.spared = 40.0
					one.wait = 6.0
	_move(one, delta)


func _roam(one: Dictionary, away: float) -> void:
	if one.spared <= 0.0:
		var found := scent(one)
		if not found.is_empty():
			one.mood = "come"
			one.food = found
			one.path = []
			one.temper = randf_range(14.0, 24.0)
			one.warned = 0
			one.wait = 0.0
			return
	if one.known > 0.5 and away < 40.0 and one.mood != "alert":
		one.mood = "alert"
		one.wait = randf_range(3.0, 5.0)
		if away < 25.0 and randf() < 0.6:
			one.node.perform("stand")
			one.wait = 4.5
		return
	if one.wait < 0.0:
		one.wait = randf_range(6.0, 16.0)
		one.mood = "rest" if sky.day_light() < 0.2 and randf() < 0.7 or randf() < 0.12 else "roam"
		if one.mood == "rest":
			one.aim = one.at
			one.wait = randf_range(25.0, 60.0)
		elif randf() < 0.7:
			var way := randf() * TAU
			var aim: Vector3 = one.home + Vector3(cos(way), 0, sin(way)) * randf_range(8.0, 70.0)
			if herds._walkable(aim.x, aim.z):
				one.aim = aim
				one.wait = 40.0
		else:
			one.aim = one.at
			if randf() < 0.25:
				one.node.perform("shake" if randf() < 0.5 else "smell")
	elif one.at.distance_to(one.aim) < 1.5 and one.wait > 16.0:
		one.wait = randf_range(4.0, 12.0)


## Comes to what it smells, with stops to sniff and look.
func _come(one: Dictionary, away: float, reachable: bool, delta: float) -> void:
	var found := scent(one)
	if found.is_empty():
		one.mood = "roam"
		one.home = one.at if one.which < 0 else one.home
		one.wait = 2.0
		return
	if found.at.distance_to(one.food.get("at", Vector3.INF)) > 3.0 and found.kind != "player":
		one.path = []
	one.food = found
	var goal: Vector3 = found.at
	var left := Vector2(goal.x - one.at.x, goal.z - one.at.z).length()
	if one.node.busy():
		one.aim = one.at
		return
	if one.wait < 0.0 and left < 60.0:
		# A stop: it smells the air, or stands up to see.
		one.wait = randf_range(5.0, 9.0)
		one.node.perform("stand" if left < 30.0 and randf() < 0.45 else "smell")
		if one.node.act == "stand":
			get_tree().create_timer(2.6).timeout.connect(one.node.release)
		return
	var fire := flames(goal)
	var watched: bool = one.known > 0.4 and away < 14.0 and reachable
	if found.kind == "player" or watched:
		# It keeps its distance from people, and loses patience if they stay.
		one.temper -= delta
		var keep := 11.0
		if away < keep and one.temper > 0.0:
			one.aim = one.at
			one.yaw = lerp_angle(one.yaw, atan2(-(player.position.x - one.at.x), -(player.position.z - one.at.z)), 1.0 - exp(-2.0 * delta))
			if away < 5.0:
				_bluff(one)
			return
		if one.temper <= 0.0:
			if one.warned == 0 and reachable and away < 22.0:
				_bluff(one)
			else:
				one.mood = "back"
				one.spared = 45.0
				_away(one, player.position)
			return
	if fire.away < FLAMES and left < FLAMES + 5.0:
		# Food beside a fire has to wait until it burns down.
		one.aim = one.at
		one.temper -= delta
		if one.temper <= 0.0:
			one.mood = "back"
			one.spared = 60.0
			_away(one, goal)
		return
	if found.kind == "kitchen" and left < 3.0:
		one.node.perform("smell")
		_kitchens = _kitchens.filter(func(k: Dictionary) -> bool: return k.at != goal)
		one.mood = "roam"
		one.aim = one.at
		one.wait = 5.0
		return
	if found.kind in ["store", "prey"] and left < 2.0 and (found.kind == "prey" or _open_way(one.at, goal)):
		one.mood = "eat"
		one.aim = one.at
		one.wait = 3.5
		one.node.perform("eat")
		if away < 45.0:
			said.emit("A bear is at your %s." % ("kill" if found.kind == "prey" else Furniture.ALL[found.store.kind].name.to_lower()))
		return
	if found.kind == "store" and left < 13.0:
		if one.path.is_empty():
			one.path = way_in(one.at, goal)
			if one.path.is_empty():
				# Shut in: it comes back to look some hours later.
				found.store.get_or_add("shut_for", {})[one.which] = sky.hours + 5.0
				one.node.perform("smell")
				one.mood = "roam"
				one.wait = 6.0
				return
		if one.at.distance_to(one.path[0] * Vector3(1, 0, 1) + Vector3(0, one.at.y, 0)) < 0.7 and one.path.size() > 1:
			one.path.pop_front()
		one.aim = one.path[0]
		return
	one.aim = goal


## A way to a store that walls and closed doors leave open, in steps of a meter; empty for none.
func way_in(from: Vector3, to: Vector3) -> Array:
	if crafting.building.near(to).is_empty():
		return [to]
	var came := {Vector2i.ZERO: Vector2i.ZERO}
	var open: Array[Vector2i] = [Vector2i.ZERO]
	var next := 0
	var place := func(cell: Vector2i) -> Vector3:
		var p := to + Vector3(cell.x, 0, cell.y)
		p.y = crafting.building.stand(Vector3(p.x, to.y + 0.1, p.z), landscape.world.height(p.x, p.z))
		return p
	var best := Vector2i.ZERO
	var found := false
	while next < open.size() and not found:
		var cell := open[next]
		next += 1
		var here: Vector3 = place.call(cell)
		for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var other := cell + step
			if came.has(other) or absi(other.x) > 14 or absi(other.y) > 14:
				continue
			var there: Vector3 = place.call(other)
			if absf(there.y - here.y) > 0.7 or not _open_way(here, there) or crafting.building.push_out(there, 0.3).distance_to(there) > 0.25:
				continue
			came[other] = cell
			open.append(other)
			if there.distance_to(from) < 1.3:
				best = other
				found = true
				break
	if not found:
		return []
	var out := []
	while best != Vector2i.ZERO:
		out.append(place.call(best))
		best = came[best]
	out.append(to)
	return out


func _eat(one: Dictionary, away: float, reachable: bool, delta: float) -> void:
	var food: Dictionary = one.food
	var there: bool = food.kind == "prey" and herds.deer.has(food.prey) or food.kind == "store" and crafting.places.has(food.store) and raw_in(food.store.store) + meals_in(food.store.store) > 0.0
	if not there or one.hunger <= 0.02:
		one.node.release()
		one.mood = "back"
		one.spared = 90.0 if one.hunger < 0.3 else 5.0
		_away(one, player.position if away < 30.0 else food.at)
		return
	if not one.node.busy():
		one.node.perform("eat")
	if one.wait < 0.0:
		one.wait = 3.5
		if food.kind == "store":
			_take(food.store.store)
			one.hunger = maxf(one.hunger - 0.06, 0.0)
		else:
			food.prey.eaten = food.prey.get("eaten", 0) + 1
			one.hunger = maxf(one.hunger - 0.06, 0.0)
			if food.prey.eaten >= Deer.ALL[food.prey.node.kind].meat:
				food.prey.node.queue_free()
				herds.deer.erase(food.prey)
	# Whoever comes for its food is warned, then struck.
	if one.known > 0.3 and reachable and away < 7.0:
		one.temper -= delta
		if away < 2.6 and one.warned > 0:
			_turn_on(one)
		elif one.warned == 0:
			_bluff(one)
		elif one.temper < -6.0:
			_turn_on(one)
	else:
		one.temper = maxf(one.temper, 0.0)


## Eats one thing of a store, raw meat and fish first.
func _take(store: Dictionary) -> void:
	for raw: bool in [true, false]:
		for key: String in store:
			var one := {key: 1}
			if (raw_in(one) if raw else meals_in(one)) > 0.0:
				store[key] -= 1
				if store[key] <= 0:
					store.erase(key)
				return


## A charge that stops short: it pounds the ground, blows, and waits for the other to leave.
func _charge(one: Dictionary, away: float, reachable: bool) -> void:
	if one.node.act == "pound" or one.node.act == "huff":
		one.aim = one.at
		if away < 2.2 and reachable:
			_turn_on(one)
		return
	if one.get("pounded", false):
		one.pounded = false
		var has_food: bool = one.food.get("kind", "") in ["store", "prey"] and one.at.distance_to(one.food.at) < 12.0
		if away < 2.8 and reachable:
			_turn_on(one)
		elif has_food:
			one.mood = "come"
			one.path = []
			one.temper = 8.0
		else:
			one.mood = "back"
			one.spared = 30.0
			_away(one, player.position)
		return
	one.aim = player.position
	if away < 3.8 or one.wait < 0.0 or not reachable:
		one.speed *= 0.3
		one.node.perform("pound" if away < 9.0 else "huff")
		_voice(one, "huff")
		one.pounded = true


func _attack(one: Dictionary, away: float, reachable: bool) -> void:
	if one.node.act == "swipe":
		one.aim = one.at
		if one.node.hits() and not one.get("landed", false) and reachable:
			var ahead := Vector3(-sin(one.yaw), 0, -cos(one.yaw))
			var to: Vector3 = (player.position - one.at) * Vector3(1, 0, 1)
			if to.length() < 2.3 and to.normalized().dot(ahead) > 0.3:
				one.landed = true
				_blow(BLOW, one.at)
		return
	if one.blows >= 3 or one.wait < 0.0 or away > 16.0 or not reachable:
		one.mood = "flee"
		one.fear = 1.0
		one.spared = 60.0
		_away(one, player.position)
		return
	one.aim = player.position
	if away < 1.9:
		one.blows += 1
		one.landed = false
		one.node.perform("swipe")


## A blow on the castaway, where the game knows blows that come from a place.
func _blow(amount: float, from: Vector3) -> void:
	for method in player.get_method_list():
		if method.name == "hurt" and method.args.size() > 2 and method.args[1].type != TYPE_STRING:
			player.call("hurt", amount, from, "a bear")


func _move(one: Dictionary, delta: float) -> void:
	var to: Vector3 = (one.aim - one.at) * Vector3(1, 0, 1)
	var left := to.length()
	var want := 0.0
	match one.mood:
		"flee": want = 8.5
		"attack": want = 7.0
		"bluff": want = 7.5
		"back": want = 2.4
		"roam": want = 0.9
		"come": want = 1.3 if one.at.distance_to(one.food.get("at", one.at)) > 30.0 else 0.8
	if one.health < HEALTH * 0.5:
		want *= 0.75
	if left < 0.35 or one.node.act in ["stand", "pound", "roar", "smell", "swipe", "huff", "shake"]:
		want = 0.0
	want = minf(want, maxf(left * 1.6, 0.4)) if want > 0.0 else 0.0
	one.speed = lerpf(one.speed, want, 1.0 - exp(-(3.0 if want > one.speed else 5.0) * delta))
	if one.mood == "attack" and one.node.act == "swipe":
		one.yaw = lerp_angle(one.yaw, atan2(-(player.position.x - one.at.x), -(player.position.z - one.at.z)), 1.0 - exp(-3.0 * delta))
	if one.speed > 0.05 and left > 0.05:
		var heading := atan2(-to.x, -to.z)
		if one.path.is_empty() or one.mood != "come":
			heading = herds._steer(one, heading)
		one.yaw = lerp_angle(one.yaw, heading, 1.0 - exp(-(4.5 if one.speed > 3.0 else 2.2) * delta))
		var next: Vector3 = one.at + Vector3(-sin(one.yaw), 0, -cos(one.yaw)) * one.speed * delta
		var held := next
		if one.at.distance_to(player.position) < 80.0:
			held = crafting.building.push_out(next, 0.32)
		if herds._walkable(held.x, held.z) and held.distance_to(next) < 0.6:
			one.stuck = one.stuck + delta if held.distance_to(one.at) < one.speed * delta * 0.3 else 0.0
			one.at = held
		else:
			one.stuck += delta
		if one.stuck > 0.4:
			# Water or a wall in the way: it turns aside, or fights with its back to it.
			one.stuck = 0.0
			if one.mood == "flee" and one.at.distance_to(player.position) < 7.0 and cornered(one, player.position):
				_turn_on(one)
			elif one.mood in ["flee", "back"]:
				_away(one, one.at + Vector3(-sin(one.yaw), 0, -cos(one.yaw)) * 4.0)
			elif one.mood == "come":
				one.spared = 30.0
				one.mood = "roam"
			else:
				one.aim = one.at
	var ground := crafting.building.stand(one.at, landscape.world.height(one.at.x, one.at.z))
	one.at.y = lerpf(one.at.y, ground, 1.0 - exp(-14.0 * delta)) if absf(one.at.y - ground) < 2.0 else ground


func _draw(one: Dictionary, delta: float) -> void:
	var node: Bear = one.node
	var far: float = one.at.distance_to(player.position)
	one.late += delta
	node.visible = far < 380.0
	if far > 380.0 or far > 70.0 and one.late < far / 3000.0:
		return
	if one.mood == "dead" and node.mover.fallen >= 1.0 and one.late < 2.0:
		return
	var mood: String = one.mood
	if mood == "roam" and one.speed < 0.2 and one.wait < 12.0:
		mood = "sniff"
	node.mover.look = player.position + Vector3(0, 1.4, 0) if one.known > 0.4 and far < 40.0 and mood in ["alert", "bluff", "attack", "come"] else null
	node.comb(node.global_position.distance_to(get_viewport().get_camera_3d().global_position))
	node.pose(one.late, one.at, one.yaw, mood)
	one.late = 0.0


## What the action key does with a dead bear that one looks at.
func offer(eye: Vector3, forward: Vector3) -> Dictionary:
	for other in get_tree().get_nodes_in_group(OFFERS):
		var its: Dictionary = other.offer(eye, forward)
		if not its.is_empty():
			return its
	for one in bears:
		var to: Vector3 = one.at + Vector3(0, 0.3, 0) - eye
		if one.mood == "dead" and to.length() < 3.8 and to.normalized().dot(forward) > 0.75:
			return {text = "Take the meat, the hide and the fat", act = func() -> void:
				player.gain("venison", Bear.ALL[one.node.kind].meat)
				player.gain("bear_hide", Bear.ALL[one.node.kind].hides)
				player.gain("fat", Bear.ALL[one.node.kind].fat)
				player.body.act("gather")
				one.node.queue_free()
				bears.erase(one)}
		if one.mood != "dead" and to.length() < 60.0 and (one.node.middle() - eye).normalized().dot(forward) > 0.996:
			return {text = "%s, %s" % [Bear.ALL[one.node.kind].name, Bear.ALL[one.node.kind].latin]}
	return {}
