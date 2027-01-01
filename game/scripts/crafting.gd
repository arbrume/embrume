## Making things, and the things that stand in the world: fires, shelters, boats.
class_name Crafting
extends Node3D

signal said(text: String)
## A store is to be opened, or the bag at a workshop, whose kind is then `work`.
signal opened(place: Dictionary)
## A boat was made from the bag.
signal launched
## Food was cooked or smoked at a place.
signal cooked(at: Vector3)
## The castaway lies down on a bed for the night.
signal resting(bed: Dictionary)

## What the action key at a fire cooks, and the word for it.
const COOKING := {cooked_fish = "Grill", cooked_venison = "Roast", cooked_mussel = "Cook"}

var player: Player
var landscape: Landscape
var sky: Sky3D
var woods: Woodcutting
var boats: Array[Boat] = []
var places: Array[Dictionary] = []
## Where the castaway wakes after dying.
var home := Vector3.ZERO
## Where they wake while no bed and no lean-to stands.
var beach := Vector3.ZERO
var building := Building.new()
var storm: Storm
var stations: Stations

var _clock := INF
var _covered := {}


func setup() -> void:
	add_child(building)
	building.setup(landscape, woods)


func can_make(recipe: Dictionary) -> String:
	if recipe.get("place", "") == "land" and landscape.cave.near(player.position):
		return "not in the cave"
	for key: String in recipe.needs:
		if not player.has(key, recipe.needs[key]):
			return "missing: " + Items.ALL[key].name.to_lower()
	if recipe.has("any") and _any(recipe.any) == "":
		return "missing: " + recipe.any
	if recipe.has("tool") and not player.has(recipe.tool):
		return "needs a " + Items.ALL[recipe.tool].name.to_lower()
	if recipe.has("boats") and Fitting.fits(recipe, self) == null:
		return "needs a boat close by that has none yet: " + " or ".join(recipe.boats.map(func(k: String) -> String: return Boat.KINDS[k].name.to_lower()))
	if recipe.has("hours"):
		return stations.problem(recipe.by, player.position)
	if recipe.has("by") and not workshop(recipe.by):
		return no_workshop(recipe.by)
	if recipe.has("fire") and fire_heat(player.position) <= 0.05:
		return "needs a fire"
	if recipe.has("timber"):
		var near := _timber(recipe)
		if near.is_empty() and not woods.near(player.position).is_empty() and recipe.has("floats"):
			return "fresh %s sinks: needs lighter trunks" % landscape.world.species(woods.near(player.position)[0].species).name
		if recipe.has("trunk"):
			if not near.any(func(t: Dictionary) -> bool: return _hull(t, recipe)):
				return "needs a thicker trunk nearby"
		else:
			var sum := 0.0
			for t in near:
				sum += t.volume
			if sum < recipe.timber:
				return "timber nearby: %.2f of %.2f m³" % [sum, recipe.timber]
	if recipe.get("place", "") == "water" and _launch_place() == Vector3.INF:
		return "needs shallow water within 14 m"
	return ""


## What a recipe takes, one line each: `icon`, `name`, `have` against what is needed, `met`.
func needs_of(recipe: Dictionary, times := 1) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for key: String in recipe.needs:
		var need: int = recipe.needs[key] * times
		out.append(_counted(key, Items.ALL[key].name, player.bag.get(key, 0), need))
	if recipe.has("any"):
		var first := _any(recipe.any)
		out.append(_counted(first if first != "" else "trout", "Any " + recipe.any, _sum(recipe.any), times))
	if recipe.has("trunk"):
		var fits := _timber(recipe).any(func(t: Dictionary) -> bool: return _hull(t, recipe))
		out.append({icon = "timber", name = "Trunk %d cm thick, nearby" % int(recipe.trunk * 100), have = "yes" if fits else "no", met = fits})
	elif recipe.has("timber"):
		var sum := 0.0
		for t in _timber(recipe):
			sum += t.volume
		out.append({icon = "timber", name = "Felled trunks nearby", have = "%.1f / %.1f m³" % [sum, recipe.timber], met = sum >= recipe.timber})
	if recipe.has("tool"):
		out.append(_counted(recipe.tool, Items.ALL[recipe.tool].name + ", kept", player.bag.get(recipe.tool, 0), 1))
	if recipe.has("boats"):
		var there := Fitting.fits(recipe, self) != null
		out.append({icon = recipe.boats[-1], name = "A boat close by, without one", have = "yes" if there else "no", met = there})
	if recipe.has("by"):
		var near := stations.problem(recipe.by, player.position) == "" if recipe.has("hours") else workshop(recipe.by)
		out.append({icon = recipe.by, name = Items.work(recipe.by) + (", ready" if recipe.has("hours") else " nearby"), have = "yes" if near else "no", met = near})
	if recipe.has("fire"):
		var warm := fire_heat(player.position) > 0.05
		out.append({icon = "campfire", name = "Burning fire nearby", have = "yes" if warm else "no", met = warm})
	if recipe.get("place", "") == "water":
		var water := _launch_place() != Vector3.INF
		out.append({icon = recipe.key, name = "Shallow water nearby", have = "yes" if water else "no", met = water})
	return out


static func no_workshop(kind: String) -> String:
	return "needs a %s nearby" % Furniture.ALL[kind].name.to_lower()


static func _counted(key: String, name: String, have: int, need: int) -> Dictionary:
	return {icon = key, name = name, have = "%d / %d" % [have, need], met = have >= need}


## How many times a recipe can be made with what is at hand.
func most(recipe: Dictionary) -> int:
	if can_make(recipe) != "":
		return 0
	if recipe.has("place") or recipe.has("boats"):
		return 1
	var count := _sum(recipe.any) if recipe.has("any") else 999
	if recipe.has("hours"):
		count = Graph.STATIONS[recipe.by].batch
	for key: String in recipe.needs:
		count = mini(count, player.bag.get(key, 0) / recipe.needs[key])
	return count


func _sum(sort: String) -> int:
	var sum := 0
	for key: String in player.bag:
		if Items.ALL[key].get("sort", "") == sort:
			sum += player.bag[key]
	return sum


func make(recipe: Dictionary, times := 1) -> void:
	var problem := can_make(recipe)
	if problem != "":
		said.emit(recipe.name + ": " + problem)
		return
	if recipe.has("hours"):
		_load(recipe, mini(times, most(recipe)))
		return
	var made := 0
	for k in mini(times, most(recipe)):
		made += _make_one(recipe)
	if recipe.get("group", "") == "Food":
		cooked.emit(player.position)
	landscape.sounds.chop()
	said.emit("Made: " + ("%d × " % made if made > 1 else "") + recipe.name.to_lower())


## Loads a station, which gives the things back after some hours.
func _load(recipe: Dictionary, times: int) -> void:
	for key: String in recipe.needs:
		player.gain(key, -recipe.needs[key] * times)
	stations.fill(recipe.by, recipe, times * int(recipe.makes))
	landscape.sounds.pick()
	said.emit("%s: %d × %s in %d hours." % [Items.work(recipe.by), times * int(recipe.makes), recipe.name.to_lower(), roundi(recipe.hours)])


## Makes a thing once and tells how many came of it.
func _make_one(recipe: Dictionary) -> int:
	var count: int = recipe.get("makes", 1)
	if recipe.has("any"):
		var used := _any(recipe.any)
		player.gain(used, -1)
		# A portion is about 350 g; a spit loses none of it to the embers.
		count = maxi(roundi(Items.ALL[used].mass / 0.35), 1)
	if recipe.get("group", "") == "Food" and recipe.has("fire") and workshop("spit"):
		count += 1
	for key: String in recipe.needs:
		player.gain(key, -recipe.needs[key])
	if recipe.has("boats"):
		Fitting.fit(Fitting.fits(recipe, self), recipe.key)
		return 1
	match recipe.get("place", ""):
		"":
			player.gain(recipe.key, count)
		"land":
			var ahead := player.position + Basis(Vector3.UP, player.yaw) * Vector3(0, 0, -2.4)
			ahead.y = landscape.world.height(ahead.x, ahead.z)
			put(recipe.key, ahead, player.yaw)
		"water":
			var near := _timber(recipe)
			if recipe.has("trunk"):
				near = near.filter(func(t: Dictionary) -> bool: return _hull(t, recipe))
			var species := woods.consume(near, recipe.timber)
			launch(recipe.key, species, _launch_place(), player.yaw)
	return count


## The first thing in the bag of a sort, such as "fish"; empty when there is none.
func _any(sort: String) -> String:
	for key: String in player.bag:
		if Items.ALL[key].get("sort", "") == sort:
			return key
	return ""


## Pays for a piece or a thing that is built, once `can_make` agrees.
func pay(what: Dictionary) -> void:
	for key: String in what.needs:
		player.gain(key, -what.needs[key])
	if what.has("timber"):
		woods.consume(woods.near(player.position), what.timber)


## Whether a trunk is thick and whole enough to be hollowed.
func _hull(t: Dictionary, recipe: Dictionary) -> bool:
	return t.diameter >= recipe.trunk and t.volume >= recipe.timber


## The trunks at hand that serve: a raft needs green wood lighter than `floats`, in kg/m³.
func _timber(recipe: Dictionary) -> Array[Dictionary]:
	return woods.near(player.position).filter(func(t: Dictionary) -> bool:
		return landscape.world.species(t.species).green <= recipe.get("floats", INF))


## A spot with water enough for a hull, the closest to the player.
func _launch_place() -> Vector3:
	for reach: float in [4.0, 6.0, 8.0, 10.0, 12.0, 14.0]:
		for k in 16:
			var angle := player.yaw + (k / 2 + k % 2) * (1 if k % 2 == 0 else -1) * TAU / 16.0
			var at := player.position + Vector3(-sin(angle), 0, -cos(angle)) * reach
			var depth := landscape.depth(at.x, at.z)
			# Not in a cave of the cliffs, through their rock.
			if depth > 0.75 and depth < 6.0 and landscape.world.height(at.x, at.z) < 0.0:
				return Vector3(at.x, 0.4, at.z)
	return Vector3.INF


func launch(kind: String, species: int, at: Vector3, yaw: float) -> Boat:
	var boat := Boat.new()
	add_child(boat)
	boat.setup(kind, species, landscape, sky)
	boat.global_transform = Transform3D(Basis(Vector3.UP, yaw), at)
	boat.said.connect(said.emit)
	boats.append(boat)
	return boat


func boat_near(at: Vector3) -> Boat:
	for boat in boats:
		if boat.global_position.distance_to(at) < Boat.KINDS[boat.kind].length * 0.5 + 1.6:
			return boat
	return null


## Stands a thing of `Furniture` on the ground or on a floor. `more` holds its fuel or contents.
func put(kind: String, at: Vector3, yaw: float, more := {}) -> Dictionary:
	var what: Dictionary = Furniture.ALL[kind]
	var node := Node3D.new()
	add_child(node)
	node.global_transform = Transform3D(Basis(Vector3.UP, yaw), at)
	Furniture.build(kind, node, landscape)
	var place := {kind = kind, node = node, yaw = yaw}
	if what.has("lit"):
		place.fuel = float(more.get("fuel", what.lit))
	if what.has("holds"):
		place.store = {}
		for key: String in more.get("store", {}):
			place.store[key] = int(more.store[key])
	place.wet = float(more.get("wet", 0.0))
	if more.get("wear", 0.0) > 0.0:
		set_wear(place, more.wear)
	if kind == "shelter":
		home = at + Basis(Vector3.UP, yaw) * Vector3(0, 0, 1.0)
	places.append(place)
	_covered.clear()
	return place


## The place by the last bed or lean-to that still stands, or the first beach.
func waking_place() -> Vector3:
	var beds := places.filter(func(p: Dictionary) -> bool: return p.kind == "shelter" or p.kind == "bed")
	if beds.any(func(p: Dictionary) -> bool: return p.node.global_position.distance_to(home) < 2.0):
		return home
	home = beach
	if not beds.is_empty():
		var last: Node3D = beds[-1].node
		home = last.global_transform * (Vector3(0, 0, 1.0) if beds[-1].kind == "shelter" else Vector3(0.9, 0, 0))
	return home


## The hours until now are no loss to the fires, as when the clock is set.
func forget() -> void:
	_clock = INF


## Burns the fires down with the hours; rain eats those without a roof.
func advance() -> void:
	var past := clampf(sky.hours - _clock, 0.0, 48.0)
	_clock = sky.hours
	for p in places:
		if p.has("fuel"):
			var drowned: bool = sky.here.get("rain", 0.0) > 0.5 and p.fuel > 0.0 and not roofed(p)
			p.fuel = maxf(p.fuel - past * (1.6 if drowned else 1.0), 0.0)
			p.node.get_node("burning").visible = p.fuel > 0.0
	# Shadows of a fire draw all that stands about it six times: only the closest one casts them.
	var closest: Node3D = null
	for p in places:
		if p.has("fuel") and p.fuel > 0.0:
			p.node.get_node("burning/light").shadow_enabled = false
			if Furniture.ALL[p.kind].has("warms") and (closest == null or p.node.global_position.distance_to(player.position) < closest.global_position.distance_to(player.position)):
				closest = p.node
	if closest:
		closest.get_node("burning/light").shadow_enabled = true


## Whether a thing stands under the roof of a building.
func roofed(place: Dictionary) -> bool:
	if not place.has("roofed") or building.changes != place.seen:
		place.seen = building.changes
		place.roofed = building.cover(place.node.global_position).roof
	return place.roofed


## Heat of the fires at a place, 1 beside one.
func fire_heat(at: Vector3) -> float:
	var heat := 0.0
	for p in places:
		var warms: float = Furniture.ALL[p.kind].get("warms", 0.0)
		if warms > 0.0 and p.fuel > 0.0:
			heat = maxf(heat, 1.0 - smoothstep(warms * 0.25, warms, p.node.global_position.distance_to(at)))
	return maxf(heat, stations.warmth(at))


## What keeps the weather off a place: a roof or not, and the share of the wind that is stopped.
func cover(at: Vector3) -> Dictionary:
	if _covered.is_empty() or _covered.at.distance_squared_to(at) > 0.1 or Time.get_ticks_msec() > _covered.until:
		_covered = building.cover(at)
		if landscape.cave.holds(at):
			_covered = {roof = true, walls = 1.0 - 0.8 * landscape.cave.daylight(at)}
		if in_lean_to(at):
			_covered = {roof = true, walls = maxf(_covered.walls, 0.88)}
		_covered.at = at
		_covered.until = Time.get_ticks_msec() + 500
	return _covered


func sheltered(at: Vector3) -> bool:
	return cover(at).roof


## The lean-to one stands in, if any.
func in_lean_to(at: Vector3) -> bool:
	return places.any(func(p: Dictionary) -> bool: return p.kind == "shelter" and p.node.global_position.distance_to(at) < 2.3)


## Whether a workshop is close enough to work at.
func workshop(kind: String) -> bool:
	return places.any(func(p: Dictionary) -> bool: return p.kind == kind and p.node.global_position.distance_to(player.position) < 5.0)


## The thing one looks at, within reach.
func thing(eye: Vector3, forward: Vector3) -> Dictionary:
	var best := {}
	var score := 0.86
	for p in places:
		var what: Dictionary = Furniture.ALL[p.kind]
		var to: Vector3 = p.node.global_position + Vector3(0, what.tall, 0) - eye
		if p.kind != "shelter" and to.length() < 2.9 + what.room and to.normalized().dot(forward) > score:
			score = to.normalized().dot(forward)
			best = p
	return best


## What the action key does with a thing: a text, and an action when there is one.
func offer(p: Dictionary) -> Dictionary:
	var what: Dictionary = Furniture.ALL[p.kind]
	if p.has("fuel") and p.wet > 0.0 and p.fuel <= 0.0:
		if storm and storm.too_wild(p):
			return {text = "%s — put out by the storm, and nothing burns in this" % what.name}
		return {text = "%s — put out by the storm: light it again" % what.name, act = func() -> void:
			p.fuel = p.wet
			p.wet = 0.0
			landscape.sounds.pick()}
	var raw := {} if p.get("fuel", 0.0) <= 0.0 or not what.get("cooks", false) else to_cook()
	if not raw.is_empty():
		var many := most(raw)
		var name: String = Items.ALL[_any(raw.any) if raw.has("any") else raw.needs.keys()[0]].name.to_lower()
		return {text = "%s the %s%s" % [COOKING[raw.key], name if many == 1 or not raw.has("any") else raw.any, " (%d)" % many if many > 1 else ""], act = func() -> void:
			player.body.act("gather")
			make(raw, many)}
	if p.has("fuel"):
		var burns := "%s — burns %d h more" % [what.name, ceili(p.fuel)] if p.fuel > 0.0 else "%s — burnt out" % what.name
		var room := floori((what.most - p.fuel) / what.stick)
		if room < 1:
			return {text = burns}
		if not player.has("stick"):
			return {text = burns + " (sticks feed it)"}
		return {text = "%s: add sticks" % burns, act = feed.bind(p)}
	if p.has("store"):
		return {text = "Open: %s" % what.name.to_lower(), act = opened.emit.bind(p)}
	if p.kind == "bed":
		if not sheltered(p.node.global_position):
			return {text = "Straw bed — needs a roof"}
		return {text = "Sleep until morning", act = func() -> void:
			home = p.node.global_position + p.node.global_basis.x * 0.9
			lie_down(p)}
	return {text = "Work at the %s" % what.name.to_lower(), act = opened.emit.bind({work = p.kind})}


## The first food in the bag that a fire cooks by itself, as its recipe.
func to_cook() -> Dictionary:
	for recipe: Dictionary in Items.RECIPES:
		if COOKING.has(recipe.key) and can_make(recipe) == "":
			return recipe
	return {}


## Whether a burning fire has room for a stick and the bag holds one.
func hungry(p: Dictionary) -> bool:
	return p.get("fuel", 0.0) > 0.0 and player.has("stick") and Furniture.ALL[p.kind].most - p.fuel >= Furniture.ALL[p.kind].stick


## Puts up to four sticks on a fire.
func feed(p: Dictionary) -> void:
	var what: Dictionary = Furniture.ALL[p.kind]
	var count := mini(mini(floori((what.most - p.fuel) / what.stick), 4), player.bag.get("stick", 0))
	player.gain("stick", -count)
	p.fuel += count * what.stick + p.wet
	p.wet = 0.0
	landscape.sounds.pick()


## Marks a thing as worn by storms, from 0 to 1, and shows it.
func set_wear(p: Dictionary, worn: float) -> void:
	p.wear = clampf(worn, 0.0, 1.0)
	p.node.basis = Basis(Vector3.UP, p.yaw) * Basis.from_euler(Vector3(-0.10 * p.wear, 0, 0.16 * p.wear))
	for part in p.node.get_children():
		if part is MeshInstance3D:
			part.set_instance_shader_parameter("wear", p.wear)


## A thing that a storm took: nothing of it comes back.
func lose(p: Dictionary) -> void:
	p.node.queue_free()
	places.erase(p)
	_covered.clear()


## Takes a thing away: what it was made of and what it held come back to the bag, but not the
## sticks of a fire.
func take_away(p: Dictionary) -> void:
	for list: Dictionary in [Furniture.ALL[p.kind].needs, p.get("store", {})]:
		for key: String in list:
			if key != "stick" or not p.has("fuel"):
				player.gain(key, list[key])
	p.node.queue_free()
	places.erase(p)
	_covered.clear()


## Share of the way between two places that no roof, wall or floor crosses.
func under_roof(from: Vector3, to: Vector3) -> float:
	var free := building.free_way(from, to)
	for p in places:
		if p.kind != "shelter" or p.node.global_position.distance_to(from) > 10.0:
			continue
		var frame: Transform3D = (p.node.global_transform * Furniture.thatch()).affine_inverse()
		var a := frame * from
		var b := frame * to
		if a.y * b.y >= 0.0:
			continue
		var share := a.y / (a.y - b.y)
		var at := a.lerp(b, share)
		if absf(at.x) < Furniture.THATCH.x * 0.5 + 0.1 and absf(at.z) < Furniture.THATCH.y * 0.5 + 0.1:
			free = minf(free, maxf(share - 0.2 / maxf(from.distance_to(to), 0.2), 0.0))
	return free


## Keeps a walker out of walls and of what stands about.
func push_out(at: Vector3) -> Vector3:
	at = building.push_out(at)
	for p in places:
		var room: float = Furniture.ALL[p.kind].room
		var off: Vector3 = at - p.node.global_position
		if room > 0.0 and absf(off.y) < 1.2 and Vector2(off.x, off.z).length() < room + 0.2:
			var flat := Vector2(off.x, off.z).normalized() if Vector2(off.x, off.z).length() > 0.001 else Vector2.RIGHT
			at.x = p.node.global_position.x + flat.x * (room + 0.2)
			at.z = p.node.global_position.z + flat.y * (room + 0.2)
	return at


## Hours from now to seven in the morning, or 0 when it is not time to sleep.
func night_left() -> float:
	var left := fposmod(7.0 - fposmod(sky.hours, 24.0), 24.0)
	return 0.0 if left < 2.0 or left > 14.0 else left


## Goes to bed; what follows is shown before the night passes.
func lie_down(bed: Dictionary) -> void:
	if night_left() > 0.0:
		resting.emit(bed)
	else:
		sleep()


## Sleeps to seven in the morning.
func sleep() -> void:
	var slept := night_left()
	if slept <= 0.0:
		said.emit("It is not time to sleep.")
		return
	sky.hours += slept
	sky.settle(player.position)
	player.food = maxf(player.food - slept * 1.6, 5.0)
	player.fighting.rest(minf(slept * 0.08, 0.75))
	player.health = minf(player.health + 30.0, player.fighting.most())
	player.stamina = 100.0
	player.warmth = maxf(player.warmth, 55.0)
	player.soaked = 0.0
	said.emit("You slept %d hours." % roundi(slept))
