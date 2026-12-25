## The looks of the old stations: thick, mossy, half fallen. What is under "fallen" lies about until
## one mends them, "mended" is what then stands, "loaded" shows while there is something in them.
class_name Ruins

## Stones of a radius of 1 m, by number and sides: a station has hundreds of them.
static var _shapes := {}

## Paving stones about a station.
const PAVED := 58
## Where the fire of a station burns, and its size.
const FIRES := {
	"kiln": [Vector3(0, 1.95, 0), 0.22],
	"furnace": [Vector3(0, 2.75, 0), 0.24],
	"resin_works": [Vector3(0, 0.30, 0.35), 0.16],
	"ice_workshop": [Vector3(1.75, 0.10, 0), 0.13],
}


static func _paving(kind: String, k: int) -> Vector3:
	var r := (3.0 if kind == "ice_workshop" else 3.4) * sqrt((k + 0.5) / PAVED)
	return Vector3(cos(k * 2.4) * r, 0, sin(k * 2.4) * r)


## All that the shapes take from the world, which only the main thread may ask.
static func survey(kind: String, frame: Transform3D, land: Landscape) -> Dictionary:
	var ground := PackedFloat32Array()
	for k in PAVED:
		var place := frame * _paving(kind, k)
		ground.append(clampf(land.world.height(place.x, place.z) - frame.origin.y, -1.5, 0.6))
	return {ground = ground, cut = land.wood_material("cut"), bark = land.bark_material(Pieces.OAK)}


## Puts the shapes of a station under its node.
static func raise(node: Node3D, shapes: Dictionary) -> void:
	for part: String in shapes:
		var body := MeshInstance3D.new()
		body.name = part
		body.mesh = shapes[part]
		node.add_child(body)


## Lights the fire of a station, or puts it out. The first one is made when it is needed, for the
## graphics card takes a moment over it.
static func burn(kind: String, node: Node3D, land: Landscape, lit: bool) -> void:
	if not FIRES.has(kind) or not lit and not node.has_node("burning"):
		return
	if not node.has_node("burning"):
		Furniture._flames(node, land, FIRES[kind][0], FIRES[kind][1], 14.0, true)
	node.get_node("burning").visible = lit


## Makes the shapes of a station into `out`, by name. It takes a second or so: a thread of its own does it.
static func shape(kind: String, facts: Dictionary, out: Dictionary) -> void:
	var cut: Material = facts.cut
	var bark: Material = facts.bark
	var old := Landscape.plain(Color(0.33, 0.29, 0.25), 0.9)
	var grey := Landscape.plain(Color(0.40, 0.39, 0.36))
	var moss := Landscape.plain(Color(0.21, 0.27, 0.10))
	var cord := Landscape.plain(Color(0.45, 0.36, 0.22))
	var dark := Landscape.plain(Color(0.05, 0.045, 0.04))
	var stands := Kit.new()
	var fallen := Kit.new()
	var mended := Kit.new()
	var loaded := Kit.new()
	_floor(stands, kind, facts.ground, grey, moss)
	match kind:
		"kiln":
			var clay := Landscape.plain(Color(0.46, 0.31, 0.22))
			_dome(stands, mended, 1.55, 2.0, clay, grey, moss)
			_rubble(fallen, Vector3(0.9, 0, 1.3), 13, clay)
			stands.add(_box(Vector3(0.62, 0.8, 0.05)), Transform3D(Basis(), Vector3(0, 0.40, 1.22)), [dark])
			# The gutter that leads the tar out, and the trough under it.
			stands.pole(Vector3(0.55, 0.42, 1.2), Vector3(0.95, 0.24, 2.3), 0.07, old, dark)
			stands.pole(Vector3(0.65, 0.12, 2.42), Vector3(1.35, 0.12, 2.42), 0.16, bark, dark)
			for k in 6:
				stands.pole(Vector3(-1.9 + 0.17 * (k % 3), 0.10 + 0.17 * (k / 3), 1.2), Vector3(-2.3 + 0.17 * (k % 3), 0.10 + 0.17 * (k / 3), 2.2), 0.085, bark, cut)
			for k in 5:
				loaded.pole(Vector3(-0.2 + 0.1 * k, 0.12, 1.15), Vector3(-0.22 + 0.11 * k, 0.2, 1.42), 0.045, bark, cut)
		"furnace":
			var burnt := Landscape.plain(Color(0.30, 0.20, 0.15))
			for j in 11:
				var y := 0.12 + 0.23 * j
				var r := 0.95 - 0.045 * j
				var to := stands if j < 7 else mended
				for k in 13:
					var a := (k + 0.5 * (j % 2)) * TAU / 13
					if j < 3 and cos(a) > 0.93:
						continue
					_stone(to, Vector3(sin(a) * r, y, cos(a) * r), 0.24, j * 13 + k, grey if (j + k) % 4 else moss if j < 6 else burnt)
			_rubble(fallen, Vector3(-1.2, 0, 0.8), 14, grey)
			stands.add(_box(Vector3(0.45, 0.55, 0.05)), Transform3D(Basis(), Vector3(0, 0.36, 0.80)), [dark])
			# Bellows on their block.
			stands.pole(Vector3(1.75, -0.1, 0.4), Vector3(1.75, 0.5, 0.4), 0.24, bark, old)
			stands.board(Vector3(1.15, 0.52, 0.35), Vector3(2.15, 0.58, 0.45), Vector2(0.62, 0.05), Vector3.UP, old)
			var skin := Landscape.plain(Color(0.30, 0.18, 0.10), 0.7)
			mended.add(Shapes.stone(0.34, 5, 14), Transform3D(Basis().scaled(Vector3(1.25, 0.8, 0.85)), Vector3(1.75, 0.68, 0.4)), [skin])
			mended.board(Vector3(1.15, 0.80, 0.35), Vector3(2.35, 0.98, 0.45), Vector2(0.58, 0.05), Vector3.UP, cut)
			mended.pole(Vector3(0.75, 0.42, 0.3), Vector3(1.25, 0.60, 0.36), 0.05, old)
			for k in 3:
				_bowl(stands, Vector3(-1.5 + 0.12 * k, 0.0, 1.5 - 0.35 * k), 0.15, 0.2, burnt)
			loaded.add(_disc(0.20, 0.02), Transform3D(Basis(), Vector3(0, 0.12, 1.05)), [_glow(Color(1.0, 0.42, 0.08), 3.0)])
		"great_loom":
			for x: float in [-1.75, 1.75]:
				stands.pole(Vector3(x, -0.3, 0), Vector3(x * 0.98, 3.1, 0), 0.16, bark, old)
				stands.pole(Vector3(x, 0.1, 1.0), Vector3(x, 1.9, 0.05), 0.09, bark, old)
				stands.pole(Vector3(x, 0.1, -1.0), Vector3(x, 1.9, -0.05), 0.09, bark, old)
			stands.pole(Vector3(-2.15, 2.95, 0), Vector3(2.15, 2.95, 0), 0.15, bark, old)
			# What is left of the roof over it.
			for x: float in [-2.7, 2.7]:
				stands.pole(Vector3(x, -0.3, -1.9), Vector3(x, 2.5 if x < 0.0 else 1.1, -1.9), 0.11, bark, old)
			stands.pole(Vector3(-2.9, 2.5, -1.9), Vector3(0.2, 2.35, -1.9), 0.09, bark, old)
			for k in 5:
				stands.pole(Vector3(-2.6 + 0.6 * k, 2.5, -2.1), Vector3(-2.4 + 0.6 * k, 3.35 - 0.2 * k, -0.3), 0.045, bark, old)
			fallen.pole(Vector3(-2.0, 0.5, 0.35), Vector3(1.75, 0.10, 0.9), 0.12, bark, old)
			for k in 14:
				fallen.pole(Vector3(-1.4 + 0.22 * k, 2.85, 0.02), Vector3(-1.4 + 0.22 * k + 0.1 * sin(k), 1.2 + 0.8 * sin(k * 2.0), 0.08), 0.007, cord, null, 1.0)
			mended.pole(Vector3(-2.0, 0.55, 0), Vector3(2.0, 0.55, 0), 0.13, bark, cut)
			var thread := _box(Vector3(0.011, 2.35, 0.011))
			for k in 60:
				mended.add(thread, Transform3D(Basis(), Vector3(-1.5 + 3.0 * k / 59.0, 1.72, 0.11)), [cord])
			mended.pole(Vector3(-1.8, 1.7, 0.2), Vector3(1.8, 1.7, 0.2), 0.045, cut)
			loaded.board(Vector3(0, 0.62, 0.125), Vector3(0, 1.62, 0.125), Vector2(3.0, 0.014), Vector3.BACK, Landscape.plain(Color(0.76, 0.70, 0.56)))
		"resin_works":
			# A long hearth with two cauldrons, and racks for what drips dry.
			for x: float in [-0.65, 0.65]:
				for k in 15:
					var a := k * TAU / 15
					if cos(a) > 0.86:
						continue
					for j in 3:
						_stone(stands if j < 2 or x < 0.0 else mended, Vector3(x + sin(a) * 0.55, 0.10 + 0.2 * j, cos(a) * 0.55), 0.17, k + j * 15, grey if (j + k) % 5 else moss)
			var black := Landscape.plain(Color(0.09, 0.085, 0.08), 0.5)
			_bowl(stands, Vector3(-0.65, 0.42, 0), 0.52, 0.5, black)
			_bowl(mended, Vector3(0.65, 0.42, 0), 0.52, 0.5, black)
			fallen.add(_lathe([[0.02, 0.0], [0.3, 0.05], [0.48, 0.25], [0.52, 0.5], [0.46, 0.48], [0.2, 0.1], [0.02, 0.06]]), Transform3D(Basis(Vector3.RIGHT, 1.9), Vector3(1.3, 0.45, 1.25)), [black])
			_rubble(fallen, Vector3(1.0, 0, 0.9), 7, grey)
			loaded.add(_disc(0.47, 0.02), Transform3D(Basis(), Vector3(-0.65, 0.84, 0)), [Landscape.plain(Color(0.72, 0.34, 0.05), 0.12)])
			loaded.add(_disc(0.47, 0.02), Transform3D(Basis(), Vector3(0.65, 0.84, 0)), [Landscape.plain(Color(0.42, 0.03, 0.03), 0.15)])
			for z: float in [-1.7, -2.5]:
				for x: float in [-1.6, 1.6]:
					stands.pole(Vector3(x, -0.3, z), Vector3(x, 2.1, z), 0.07, bark, old)
				stands.pole(Vector3(-1.85, 2.0, z), Vector3(1.85, 1.95, z), 0.05, bark, old)
			var cloths := [Color(0.50, 0.10, 0.07), Color(0.62, 0.42, 0.18), Color(0.42, 0.36, 0.27)]
			for k in 5:
				var x := -1.3 + 0.62 * k
				var long := 0.7 + 0.45 * absf(sin(k * 1.9))
				stands.board(Vector3(x, 1.97, -1.7), Vector3(x + 0.05, 1.97 - long, -1.68), Vector2(0.42, 0.01), Vector3.BACK, Landscape.plain(cloths[k % 3]))
		"ice_workshop":
			var bone := Landscape.plain(Color(0.76, 0.73, 0.65), 0.7)
			var ice := Landscape.plain(Color(0.62, 0.76, 0.84), 0.25)
			# Ribs of a whale over walls of cut ice.
			for k in 5:
				var x := -1.8 + 0.9 * k
				for side: float in [-1.0, 1.0]:
					var to := mended if k == 3 and side > 0.0 else stands
					Seams.rib(to, Vector3(x, -0.1, 2.0 * side), -side, 2.7, 0.10, bone)
			stands.pole(Vector3(-2.1, 2.62, 0), Vector3(1.0, 2.62, 0), 0.09, bone)
			fallen.pole(Vector3(0.9, 0.10, 2.5), Vector3(2.2, 0.16, 1.6), 0.09, bone)
			for j in 4:
				for k in 6:
					if (j == 3 and k % 2 == 0) or (j == 2 and k == 5):
						continue
					stands.add(_box(Vector3(0.66, 0.30, 0.42)), Transform3D(Basis(Vector3.UP, 0.04 * sin(k * 3.0 + j)), Vector3(-1.75 + 0.68 * k + 0.17 * (j % 2), 0.14 + 0.31 * j, -2.05)), [ice])
			# The bench, with a flat stone to strike on, and a small hearth.
			for x: float in [-0.75, 0.75]:
				_stone(stands, Vector3(x, 0.25, 0), 0.38, int(x * 10.0) + 20, grey)
			stands.board(Vector3(-1.05, 0.66, 0), Vector3(1.05, 0.66, 0), Vector2(0.72, 0.12), Vector3.UP, old)
			stands.stone(Vector3(-0.55, 0.78, 0), 0.22, 4, grey)
			stands.pole(Vector3(0.25, 0.75, -0.2), Vector3(0.7, 0.75, 0.1), 0.02, cut, cut)
			for k in 8:
				var a := k * TAU / 8
				_stone(stands, Vector3(1.75 + cos(a) * 0.36, 0.08, sin(a) * 0.36), 0.15, k + 40, grey)
			loaded.stone(Vector3(0.05, 0.78, 0.05), 0.07, 8, Landscape.plain(Color(0.90, 0.48, 0.06), 0.1))
	for part: Array in [["stands", stands], ["fallen", fallen], ["mended", mended], ["loaded", loaded]]:
		out[part[0]] = part[1].mesh()


static func _rock(radius: float, which: int, sides: int) -> Array:
	var key := Vector2i(which, sides)
	if not _shapes.has(key):
		var flat := SurfaceTool.new()
		flat.create_from(Shapes.stone(1.0, which, sides), 0)
		flat.deindex()
		_shapes[key] = flat.commit()
	return [_shapes[key], Basis().scaled(Vector3.ONE * radius)]


## Old paving on the ground as it lies, with moss between, and stones under what stands over a dip.
static func _floor(kit: Kit, kind: String, ground: PackedFloat32Array, grey: Material, moss: Material) -> void:
	for k in PAVED:
		var at := _paving(kind, k)
		var r := at.length()
		var size := 0.30 + 0.09 * sin(k * 1.7)
		at.y = ground[k]
		while true:
			var rock := _rock(size, k % 9, 10)
			kit.add(rock[0], Transform3D(Basis(Vector3.UP, k * 2.4).scaled(Vector3(1.0, 0.45, 1.0)) * rock[1], at - Vector3(0, 0.05, 0)), [moss if k % 5 == 0 else grey])
			at.y += 0.2
			if r > 2.2 or at.y > 0.05:
				break


static func _stone(kit: Kit, at: Vector3, radius: float, which: int, material: Material) -> void:
	var rock := _rock(radius, which % 23, 9)
	kit.add(rock[0], Transform3D(Basis(Vector3.UP, which * 2.4) * rock[1], at), [material])


static func _rubble(kit: Kit, at: Vector3, count: int, material: Material) -> void:
	for k in count:
		var r := 0.55 * sqrt(fposmod(k * 0.755, 1.0)) * 1.5
		_stone(kit, at + Vector3(cos(k * 2.4) * r, 0.08 + 0.22 * maxf(0.5 - r, 0.0), sin(k * 2.4) * r), 0.14 + 0.05 * sin(k * 2.0), k + 3, material)


## A dome of stones and clay with its door to the front; the crown on one side is what fell.
static func _dome(stands: Kit, mended: Kit, radius: float, tall: float, clay: Material, grey: Material, moss: Material) -> void:
	for j in 9:
		var up := (j + 0.3) / 9.0
		var r := radius * sqrt(maxf(1.0 - up * up, 0.02))
		var count := maxi(roundi(r * 13.0), 5)
		for k in count:
			var a := (k + 0.5 * (j % 2)) * TAU / count
			if j < 4 and absf(wrapf(a, -PI, PI)) < 0.30:
				continue
			var to := mended if j > 4 and sin(a + 0.6) > 0.1 else stands
			_stone(to, Vector3(sin(a) * r, up * tall, cos(a) * r), 0.27, j * 17 + k, moss if (j * 5 + k) % 11 == 0 else grey if (j + k) % 5 == 0 else clay)


static func _box(size: Vector3) -> BoxMesh:
	var box := BoxMesh.new()
	box.size = size
	return box


static func _disc(radius: float, thick: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = thick
	mesh.radial_segments = 20
	return mesh


static func _bowl(kit: Kit, at: Vector3, radius: float, tall: float, material: Material) -> void:
	kit.add(_lathe([[0.02, 0.0], [radius * 0.6, tall * 0.08], [radius * 0.93, tall * 0.45], [radius, tall], [radius * 0.92, tall * 0.98], [radius * 0.84, tall * 0.5], [radius * 0.5, tall * 0.18], [0.02, tall * 0.12]]),
		Transform3D(Basis(), at), [material])


## A body turned on a wheel, from [radius, height] of its outline.
static func _lathe(outline: Array) -> ArrayMesh:
	const SIDES := 22
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in outline.size() - 1:
		var a: Array = outline[k]
		var b: Array = outline[k + 1]
		var out := Vector2(b[1] - a[1], a[0] - b[0]).normalized()
		for j in SIDES:
			var s := j * TAU / SIDES
			var t := (j + 1) * TAU / SIDES
			var p := func(q: Array, turn: float) -> Vector3: return Vector3(cos(turn) * q[0], q[1], sin(turn) * q[0])
			for c: Array in [[a, s], [b, s], [b, t], [a, s], [b, t], [a, t]]:
				tool.set_normal(Vector3(cos(c[1]) * out.x, out.y, sin(c[1]) * out.x))
				tool.set_uv(Vector2(c[1], c[0][1]))
				tool.add_vertex(p.call(c[0], c[1]))
	return tool.commit()


## As bright as if it glowed, with the shader that is in use all over: a new one would halt the game.
static func _glow(color: Color, strength: float) -> ShaderMaterial:
	var material := Landscape.plain(color)
	material.set_shader_parameter("base_color", Vector3(color.r, color.g * color.g, color.b * color.b) * strength)
	return material
