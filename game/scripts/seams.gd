## Raw things of the islands: clay, roots, ores, cotton, resin and others. Which cell of the ground
## holds one follows from its place alone, by the rules of `Graph.FOUND`; `Gathering` shows and gives them.
class_name Seams

## Ground wetter than this lies beside a stream, and wetter than a bed is in it.
const BANK := 7.0


## Every raw thing that is laid out here.
static func kinds() -> Array:
	return Graph.FOUND.keys().filter(func(k: String) -> bool: return Graph.FOUND[k].from == "seam")


## The raw thing of a cell, as {kind, at} and the way it leans, or nothing. `ground` is that of
## `EmbrumeWorld.ground`.
static func at(land: Landscape, cell: Vector2i, place: Vector3, ground: Vector4) -> Dictionary:
	var biome := -1
	var dice := 20
	for kind: String in Graph.FOUND:
		var rule: Dictionary = Graph.FOUND[kind]
		if rule.from != "seam":
			continue
		dice += 1
		if Gathering.dice(cell, dice) > rule.luck:
			continue
		if biome < 0:
			biome = land.world.biome(place.x, place.z)
		if not biome in rule.biomes:
			continue
		if rule.has("belt"):
			var latitude := land.world.latitude(place.z).x
			if latitude < rule.belt[0] or latitude > rule.belt[1]:
				continue
		var spot: Variant = _spot(land, rule.where, place, ground)
		if spot != null:
			return {kind = kind, at = spot, upright = rule.where != "slope" and rule.where != "beach"}
	return {}


## Where a thing lies if this is its kind of place, or null.
static func _spot(land: Landscape, where: String, place: Vector3, ground: Vector4) -> Variant:
	var flat := land.world.normal(place.x, place.z).y
	match where:
		"bank":
			return place if place.y > 2.6 and ground.w > BANK and flat > 0.85 else null
		"wood":
			return place if place.y > 2.6 and ground.z < 0.6 and flat > 0.85 else null
		"open":
			return place if place.y > 2.6 and ground.z >= 0.6 and flat > 0.9 else null
		"slope":
			return place if place.y > 6.0 and flat < 0.9 and flat > 0.6 else null
		"beach":
			return place if place.y > 0.35 and place.y < 3.5 and flat > 0.85 else null
		"trunk":
			for t in land.world.trees_near(place.x, place.z, 2.4):
				if t.z > 12.0:
					var trunk := Vector2(t.x, t.y)
					var side := Vector2(place.x, place.z) - trunk
					var thick: float = land.forest.look(int(t.w)).get("trunk", 0.10 + t.z * 0.009)
					side = (side.normalized() if side.length() > 0.01 else Vector2.RIGHT) * thick
					return Vector3(trunk.x + side.x, land.world.height(trunk.x, trunk.y) + 1.15, trunk.y + side.y)
	return null


## What the bag lacks to take a thing: the name of a tool, or nothing.
static func lacks(kind: String, player: Player) -> String:
	var tool: String = Graph.FOUND[kind].get("tool", "") if Graph.FOUND[kind].from == "seam" else ""
	return "" if tool == "" or player.owns(tool) else Items.ALL[tool].name.to_lower()


static func gives(kind: String) -> int:
	return 2 if kind == "fibre" else 3 if kind == "berries" else Graph.FOUND[kind].get("gives", 1)


## The look of a raw thing where it lies.
static func look(kind: String, land: Landscape) -> ArrayMesh:
	var kit := Kit.new()
	var bark := land.bark_material(Pieces.OAK)
	var cut := land.wood_material("cut")
	match kind:
		"clay":
			var clay := Landscape.plain(Color(0.47, 0.43, 0.40), 0.6)
			for k in 4:
				kit.add(Shapes.stone(0.15 - 0.02 * k, 40 + k, 14), Transform3D(Basis().scaled(Vector3(1.3, 0.55, 1.1)), Vector3(cos(k * 1.9) * 0.16, 0.03, sin(k * 1.9) * 0.16)), [clay])
		"pine_root":
			var red := Landscape.plain(Color(0.55, 0.20, 0.07), 0.45)
			kit.pole(Vector3(0, -0.15, 0), Vector3(0.03, 0.42, 0.02), 0.17, bark, red, 0.8)
			for k in 7:
				var a := k * 0.95
				var way := Vector3(cos(a), 0, sin(a))
				kit.pole(way * 0.10 + Vector3(0, 0.16, 0), way * 0.55 + Vector3(0, -0.04, 0), 0.05, bark, red, 0.5)
				kit.pole(way * 0.12 + Vector3(0, 0.25, 0), way * 0.26 + Vector3(0, 0.50 + 0.08 * sin(k * 2.0), 0), 0.028, red, red, 0.3)
		"copper_ore", "tin_ore":
			var copper := kind == "copper_ore"
			var rock := Landscape.plain(Color(0.25, 0.20, 0.16) if copper else Color(0.42, 0.39, 0.35))
			var vein := Landscape.plain(Color(0.10, 0.42, 0.33) if copper else Color(0.05, 0.05, 0.06), 0.35 if not copper else 0.7)
			var which := 51 if copper else 52
			kit.stone(Vector3(0, 0.12, 0), 0.62, which, rock).stone(Vector3(0.45, 0.05, 0.25), 0.36, 53, rock)
			# The ore shows where the rock comes to the light, in patches.
			var face: PackedVector3Array = Shapes.stone(0.62, which, 12).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			for k in 60:
				var at := face[(k * 37) % face.size()]
				if at.y < -0.05 or sin(at.x * 7.0) + cos(at.z * 8.0 + at.y * 5.0) < -0.3:
					continue
				var size := (0.10 if copper else 0.05) * (0.6 + 0.8 * fposmod(k * 0.43, 1.0))
				kit.add(Shapes.stone(size, 60 + k, 8), Transform3D(Basis(Vector3.UP, which * 2.4) * Basis(Quaternion(Vector3.UP, at.normalized())).scaled(Vector3(1.4, 0.25, 1.0)), Basis(Vector3.UP, which * 2.4) * at + Vector3(0, 0.12, 0)), [vein])
		"cotton":
			kit.add(_shrub(11, 0.75, 90, 0.05, Color(0.22, 0.28, 0.09)), Transform3D(), [Landscape.painted(0.8)])
			var white := Landscape.plain(Color(0.93, 0.92, 0.87))
			for k in 22:
				var a := k * 2.4
				var r := 0.10 + 0.24 * fposmod(k * 0.755, 1.0)
				kit.add(Shapes.stone(0.042, k, 8), Transform3D(Basis().scaled(Vector3(1, 1.3, 1)), Vector3(cos(a) * r, 0.30 + 0.44 * fposmod(k * 0.570, 1.0), sin(a) * r)), [white])
		"abaca":
			var stalk := Landscape.plain(Color(0.36, 0.36, 0.16), 0.5)
			var tool := SurfaceTool.new()
			tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			for k in 5:
				var foot := Vector3(cos(k * 1.3) * 0.32 * float(k > 0), 0, sin(k * 1.3) * 0.32 * float(k > 0))
				var tall := 2.6 - 0.35 * k
				kit.pole(foot - Vector3(0, 0.1, 0), foot * 1.15 + Vector3(0, tall, 0), 0.11 - 0.012 * k, stalk, null, 0.6)
				for j in 6:
					_leaf(tool, foot * 1.15 + Vector3(0, tall - 0.05, 0), k * 0.7 + j * 1.05, 1.7 - 0.12 * k, 0.24, 0.9)
			kit.add(tool.commit(), Transform3D(), [Landscape.painted(0.5)])
		"bark":
			kit.add(_shrub(12, 1.25, 170, 0.085, Color(0.09, 0.20, 0.04)), Transform3D(), [Landscape.painted(0.9)])
			var pale := Landscape.plain(Color(0.62, 0.36, 0.20))
			for k in 5:
				var a := k * 1.35
				var top := Vector3(cos(a) * 0.32, 0.95, sin(a) * 0.32)
				kit.pole(Vector3(cos(a) * 0.05, -0.05, sin(a) * 0.05), top * 0.5, 0.035, pale).pole(top * 0.5, top, 0.028, bark)
		"dyewood":
			var red := Landscape.plain(Color(0.50, 0.05, 0.03), 0.6)
			for k in 4:
				kit.pole(Vector3(-0.42, 0.07 + 0.12 * (k / 3), -0.17 + 0.15 * (k % 3)), Vector3(0.40, 0.08 + 0.12 * (k / 3), -0.14 + 0.15 * (k % 3) + 0.05 * sin(k)), 0.075, bark, red)
		"resin":
			var gum := Landscape.plain(Color(0.78, 0.40, 0.07), 0.12)
			for k in 7:
				kit.add(Shapes.stone(0.055 - 0.004 * k, 70 + k, 10), Transform3D(Basis().scaled(Vector3(0.9, 1.7, 0.9)), Vector3(0.02 * sin(k * 2.0), 0.22 - 0.085 * k, 0.02 * cos(k * 3.0))), [gum])
		"amber":
			var gold := Landscape.plain(Color(0.90, 0.48, 0.06), 0.08)
			for k in 3:
				kit.stone(Vector3(0.07 * k - 0.05, 0.015, 0.04 * sin(k * 2.0)), 0.05 - 0.01 * k, 80 + k, gold)
		"whale_bone":
			var bone := Landscape.plain(Color(0.78, 0.74, 0.64))
			for k in 5:
				kit.stone(Vector3(-0.8 + 0.4 * k, 0.05, 0), 0.17, 90 + k, bone)
				for side: float in [-1.0, 1.0]:
					if (k + int(side > 0.0)) % 4 == 3:
						continue
					rib(kit, Vector3(-0.8 + 0.4 * k, 0.05, 0.1 * side), side, 1.15 - 0.08 * absf(k - 2.0), 0.045, bone)
	return kit.mesh()


## A rib that rises from a spine along x and bends back over it.
static func rib(kit: Kit, foot: Vector3, side: float, tall: float, thick: float, bone: Material) -> void:
	var was := foot
	for j in range(1, 11):
		var t := j / 10.0
		var next := foot + Vector3(0.10 * t, tall * sin(t * 1.5), side * tall * 0.62 * sin(t * 2.3))
		kit.pole(was, next, thick * (1.1 - 0.8 * t), bone, null, 0.93)
		was = next


## A leaf like that of a banana, seen from both sides: out, up and over.
static func _leaf(tool: SurfaceTool, from: Vector3, turn: float, long: float, wide: float, lift: float) -> void:
	var out := Vector3(cos(turn), 0, sin(turn))
	var across := Vector3(-out.z, 0, out.x)
	var rows := []
	for k in 13:
		var t := k / 12.0
		var way := (out * 0.85 + Vector3.UP * (lift - 2.3 * t)).normalized()
		var up := across.cross(way)
		up = up if up.dot(Vector3.UP) + up.dot(out) > 0.0 else -up
		rows.append({at = from + out * long * t * 0.85 + Vector3.UP * long * (lift * t - 1.15 * t * t), up = up,
			half = wide * 0.72 * sin(PI * clampf(t * 0.94 + 0.05, 0.0, 1.0)), green = Color(0.10, 0.23, 0.05).lerp(Color(0.19, 0.31, 0.07), t)})
	for k in 12:
		for side: float in [-1.0, 1.0]:
			# Each half rises from the midrib.
			for corner: Array in [[k, 0.0], [k, side], [k + 1, side], [k, 0.0], [k + 1, side], [k + 1, 0.0]]:
				var row: Dictionary = rows[corner[0]]
				tool.set_color(row.green if corner[1] != 0.0 else row.green.lightened(0.16))
				tool.set_normal((row.up - across * side * 0.35).normalized())
				tool.add_vertex(row.at + (across * corner[1] + row.up * absf(corner[1]) * 0.3) * row.half)


static func _shrub(which: int, tall: float, leaves: int, size: float, color: Color) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var random := RandomNumberGenerator.new()
	random.seed = which
	for k in leaves:
		var a := random.randf() * TAU
		var r := 0.42 * tall * sqrt(random.randf())
		var at := Vector3(cos(a) * r, tall * random.randf_range(0.18, 1.0) * (1.0 - 0.8 * r * r / (tall * tall)), sin(a) * r)
		var out := Vector3(cos(a + random.randfn(0, 0.5)), random.randf_range(-0.3, 0.5), sin(a)).normalized() * size
		var side := out.cross(Vector3(random.randf() - 0.5, 1.0, random.randf() - 0.5)).normalized() * size * 0.55
		var shade := color.lerp(color.lightened(0.18), random.randf())
		for p: Vector3 in [at - out, at + side, at + out, at - out, at + out, at - side]:
			tool.set_color(shade)
			tool.set_normal((Vector3.UP + at.normalized()).normalized())
			tool.add_vertex(p)
	return tool.commit()
