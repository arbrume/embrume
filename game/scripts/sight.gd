## Tells in words and numbers what the game shows: its state, and what a point of the picture is.
class_name Sight

## How far the ground is searched, and the trees.
const FAR := 12000.0
const WOODS := 900.0


static func state(game: Node) -> Dictionary:
	var player: Player = game.player
	var sky: Sky3D = game.sky
	var window := game.get_viewport() as Window
	return {
		game = ProjectSettings.globalize_path("res://"), world = game.folder, data = game.data, seed = game.world.seed(),
		eye = _numbers(game.camera.global_position), camera = var_to_str(game.camera.global_transform), fov = game.camera.fov,
		player = _numbers(player.position), yaw = player.yaw, pitch = player.pitch, who = player.body.who if player.body else "",
		boat = player.boat.kind if player.boat else "", swimming = player.swimming, time = game.time, hours = sky.hours, speed = sky.speed,
		weather = var_to_str(sky.here), wind = [sky.wind.x, sky.wind.y], settings = game.menu.values,
		window = [window.size.x, window.size.y], fps = Engine.get_frames_per_second(), forest = str(game.landscape.forest.statistics()), test = Trial.words(),
	}


## What lies behind a point of the picture, given in the units of the interface.
static func at(game: Node, point: Vector2) -> Dictionary:
	var camera: Camera3D = game.camera
	var from := camera.project_ray_origin(point)
	var way := camera.project_ray_normal(point)
	var out := {point = [point.x, point.y]}
	var reach := _march(game, from, way)
	if reach < FAR:
		var hit := from + way * reach
		hit.y += Horizon.sinking_at(hit)
		var depth: float = game.landscape.depth(hit.x, hit.z)
		out.surface = "sea" if depth > 0.0 and hit.y > -depth + 0.5 else "ground"
		out.place = _numbers(hit)
		out.distance = snappedf(reach, 0.01)
		out.biome = game.world.biome(hit.x, hit.z)
		var ground: Vector4 = game.world.ground(hit.x, hit.z)
		out.ground = {temperature = ground.x, moisture = ground.y, light = ground.z, wetness = ground.w}
	else:
		out.surface = "sky"
	out.trees = _trees(game, from, way, minf(reach + 3.0, WOODS))
	out.things = _things(game, from, way, reach + 3.0)
	return out


## Distance along a ray to the ground or the sea.
static func _march(game: Node, from: Vector3, way: Vector3) -> float:
	var along := 0.0
	while along < FAR:
		var p := from + way * along
		p.y += Horizon.sinking_at(p)
		var rock: EmbrumeCrag = game.landscape.crags.rock
		var over: float = rock.clearance(p) if rock.holds(p) else p.y - game.world.height(p.x, p.z)
		if game.landscape.depth(p.x, p.z) > 0.0:
			over = minf(over, p.y - game.landscape.sea_height(p.x, p.z, game.time))
		if over < 0.03 + along * 0.0005:
			return along
		along += clampf(over * 0.4, 0.05 + along * 0.0005, 12.0 + along * 0.02)
	return FAR


## The standing trees whose crown or trunk the ray crosses, the nearest first.
static func _trees(game: Node, from: Vector3, way: Vector3, reach: float) -> Array:
	var found := {}
	var along := 0.0
	while along < reach:
		var p := from + way * along
		for t: Vector4 in game.world.trees_near(p.x, p.z, 14.0):
			if found.has(int(t.w)):
				continue
			var foot := Vector3(t.x, game.world.height(t.x, t.y), t.y)
			foot.y -= Horizon.sinking_at(foot)
			var near := Geometry3D.get_closest_points_between_segments(from, from + way * reach, foot, foot + Vector3(0, t.z, 0))
			var miss := near[0].distance_to(near[1])
			var look: Dictionary = game.landscape.forest.look(int(t.w))
			if look.is_empty() or miss > look.crown + 0.3:
				continue
			var species: Dictionary = game.world.species(game.world.tree_species(int(t.w)))
			found[int(t.w)] = {
				id = int(t.w), species = species.key, latin = species.latin, height = snappedf(t.z, 0.01),
				place = _numbers(foot + Vector3.UP * Horizon.sinking_at(foot)), distance = snappedf(from.distance_to(near[0]), 0.1), from_axis = snappedf(miss, 0.01),
				hit_height = snappedf(near[1].y - foot.y, 0.1), model = look.model, scale = snappedf(look.scale, 0.001), yaw = snappedf(look.yaw, 0.001),
			}
		along += 12.0
	var out := found.values()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.distance < b.distance)
	return out.slice(0, 6)


## Boats, fires, buildings, animals, trunks and the castaway near the ray.
static func _things(game: Node, from: Vector3, way: Vector3, reach: float) -> Array:
	var out := []
	var look := func(what: String, place: Vector3, size: float) -> void:
		place.y -= Horizon.sinking_at(place)
		var near := Geometry3D.get_closest_point_to_segment(place, from, from + way * reach)
		if near.distance_to(place) < size:
			out.append({what = what, distance = snappedf(from.distance_to(place), 0.1)})
	for boat: Boat in game.crafting.boats:
		look.call(boat.kind, boat.global_position, Boat.KINDS[boat.kind].length * 0.5)
	for p: Dictionary in game.crafting.places:
		look.call(p.kind, p.node.global_position, 2.0)
	for d: Dictionary in game.herds.deer:
		look.call(d.node.kind, d.at + Vector3(0, 0.6, 0), 1.2)
	for b: Dictionary in game.bears.bears:
		look.call(b.node.kind, b.at + Vector3(0, 0.5, 0), 1.0)
	for pack: Hunters in game.hunters:
		for h in pack.animals:
			look.call(h.node.kind, h.at + Vector3(0, 0.5, 0), 0.9)
	for f: Dictionary in game.shoals.fish:
		look.call(f.kind, f.at, 0.5)
	for piece: Dictionary in game.crafting.building.near(from):
		var share := Building._hit(piece, from, from + way * reach)
		if share < 1.0:
			out.append({what = piece.kind, cell = str(piece.cell), turn = piece.turn, strength = snappedf(piece.strength, 0.01), distance = snappedf(share * reach, 0.1)})
	for t: Dictionary in game.woods.trunks:
		var pair := Geometry3D.get_closest_points_between_segments(from, from + way * reach, t.a, t.b)
		if pair[0].distance_to(pair[1]) < t.diameter * 0.5 + 0.2:
			out.append({what = "felled trunk", species = game.world.species(t.species).key, distance = snappedf(from.distance_to(pair[0]), 0.1)})
	for t: Dictionary in game.landscape.forest.things(from + way * minf(reach, 40.0) * 0.5, minf(reach, 40.0) * 0.5 + 5.0):
		var end: Vector3 = t.along * t.size * 0.5
		var pair := Geometry3D.get_closest_points_between_segments(from, from + way * reach, t.place - end, t.place + end)
		if pair[0].distance_to(pair[1]) < (t.height if end else t.size) * 0.6 + 0.1:
			out.append({what = t.what, model = t.model, size = snappedf(t.size, 0.01), place = _numbers(t.place), distance = snappedf(from.distance_to(pair[0]), 0.1)})
	if game.player.third:
		look.call("the castaway", game.player.position + Vector3.UP, 0.9)
	return out


static func _numbers(v: Vector3) -> Array:
	return [snappedf(v.x, 0.001), snappedf(v.y, 0.001), snappedf(v.z, 0.001)]
