## Things that stand on the ground or on a floor: fires, storage, workshops, beds, the lean-to.
##
## `needs` items and `timber` in cubic meters of trunks nearby; `by` a workshop close by.
## `room` is the radius that walkers go around, `tall` the height one looks at.
## A fire has the hours it burns when lit (`lit`) and at most (`most`), the hours a stick feeds it
## (`stick`), and how far it warms (`warms`, none for a light only). A store has its `holds`, in kg.
class_name Furniture

## Width and length of the thatch of a lean-to.
const THATCH := Vector2(3.2, 3.05)

const ALL := {
	"campfire": {name = "Campfire", group = "Fire", needs = {"stick": 8, "stone": 6}, room = 0.4, tall = 0.3,
		lit = 8.0, most = 14.0, stick = 1.0, warms = 6.0, cooks = true},
	"spit": {name = "Cooking fire with a spit", group = "Fire", needs = {"stick": 14, "stone": 8, "rope": 1}, room = 0.6, tall = 0.5,
		lit = 8.0, most = 16.0, stick = 1.0, warms = 6.0, cooks = true, roasts = true},
	"hearth": {name = "Stone hearth", group = "Fire", needs = {"stick": 6, "stone": 20}, room = 0.75, tall = 0.5,
		lit = 10.0, most = 30.0, stick = 2.0, warms = 8.5, cooks = true},
	"torch_post": {name = "Standing torch", group = "Fire", needs = {"stick": 3, "fibre": 4}, room = 0.12, tall = 1.5,
		lit = 10.0, most = 12.0, stick = 4.0},
	"beacon": {name = "Signal fire", group = "Fire", needs = {"stick": 10, "stone": 8}, timber = 0.35, room = 0.95, tall = 0.8,
		lit = 8.0, most = 12.0, stick = 0.5, warms = 10.0, cooks = true},
	"basket": {name = "Basket", group = "Storage", needs = {"fibre": 12, "stick": 4}, room = 0.3, tall = 0.3, holds = 25.0},
	"wood_rack": {name = "Wood rack", group = "Storage", needs = {"stick": 8, "rope": 1}, room = 0.6, tall = 0.6, holds = 90.0, only = ["stick", "torch"]},
	"chest": {name = "Chest", group = "Storage", needs = {"rope": 1}, timber = 0.08, by = "workbench", room = 0.5, tall = 0.4, holds = 120.0},
	"workbench": {name = "Workbench", group = "Workshops", needs = {"stone": 4, "rope": 1}, timber = 0.10, room = 0.75, tall = 0.8},
	"loom": {name = "Loom", group = "Workshops", needs = {"stick": 10, "rope": 3}, by = "workbench", room = 0.6, tall = 1.0},
	"tanning_frame": {name = "Tanning frame", group = "Workshops", needs = {"stick": 8, "rope": 3}, room = 0.6, tall = 1.0},
	"smoking_rack": {name = "Smoking rack", group = "Workshops", needs = {"stick": 14, "rope": 2, "stone": 8}, room = 0.75, tall = 0.9},
	"bed": {name = "Straw bed", group = "Shelter", needs = {"stick": 8, "fibre": 12}, room = 0.0, tall = 0.3},
	"shelter": {name = "Lean-to", group = "Shelter", needs = {"stick": 14, "rope": 3, "fibre": 10}, room = 0.0, tall = 0.6},
}


static func build(kind: String, node: Node3D, land: Landscape) -> void:
	var kit := Kit.new()
	var cut := land.wood_material("cut")
	var planks := land.wood_material("planks")
	var bark := land.bark_material(Pieces.OAK)
	var grey := Landscape.plain(Color(0.42, 0.40, 0.38))
	var cord := Landscape.plain(Color(0.45, 0.36, 0.22))
	match kind:
		"campfire":
			_ring(kit, grey, 9, 0.45, 0.12)
			_cone(kit, bark, cut, 6, 0.24)
			_flames(node, land, Vector3(0, 0.05, 0), 0.16, 16.0, true)
		"spit":
			_ring(kit, grey, 11, 0.55, 0.12)
			_cone(kit, bark, cut, 7, 0.26)
			for x: float in [-0.8, 0.8]:
				kit.pole(Vector3(x, -0.2, 0), Vector3(x, 1.0, 0), 0.03, bark, cut)
				for z: float in [-0.12, 0.12]:
					kit.pole(Vector3(x, 0.94, 0), Vector3(x, 1.12, z), 0.018, bark, cut)
			kit.pole(Vector3(-1.0, 1.02, 0), Vector3(1.05, 1.02, 0), 0.022, cut)
			_flames(node, land, Vector3(0, 0.05, 0), 0.18, 16.0, true)
		"hearth":
			_ring(kit, grey, 14, 0.62, 0.15)
			for k in 9:
				var a := PI + (k - 4) * 0.33
				for j in 3:
					kit.stone(Vector3(sin(a) * 0.68, 0.16 + j * 0.19, cos(a) * 0.68), 0.16 - 0.012 * j, k * 3 + j, grey)
			for k in 4:
				kit.pole(Vector3(-0.35, 0.09 + 0.10 * (k / 2), -0.14 + 0.28 * (k % 2)), Vector3(0.35, 0.09 + 0.10 * (k / 2), 0.14 - 0.28 * (k % 2)), 0.055, bark, cut)
			_flames(node, land, Vector3(0, 0.15, 0), 0.24, 20.0, true)
		"torch_post":
			kit.pole(Vector3(0, -0.3, 0), Vector3(0, 1.5, 0), 0.03, bark, cut)
			for k in 7:
				kit.pole(Vector3(cos(k * 0.9) * 0.03, 1.38, sin(k * 0.9) * 0.03), Vector3(cos(k * 0.9) * 0.055, 1.62, sin(k * 0.9) * 0.055), 0.018, cord)
			_flames(node, land, Vector3(0, 1.6, 0), 0.06, 12.0, false)
		"beacon":
			_ring(kit, grey, 16, 0.95, 0.14)
			for k in 5:
				for side: float in [-0.42, 0.42]:
					var y := 0.10 + k * 0.17
					if k % 2 == 0:
						kit.pole(Vector3(-0.68, y, side), Vector3(0.68, y, side), 0.09, bark, cut)
					else:
						kit.pole(Vector3(side, y, -0.68), Vector3(side, y, 0.68), 0.09, bark, cut)
			_cone(kit, bark, cut, 9, 0.3)
			_flames(node, land, Vector3(0, 0.6, 0), 0.42, 38.0, true)
		"basket":
			for k in 14:
				var a := k * TAU / 14
				kit.pole(Vector3(cos(a) * 0.20, 0, sin(a) * 0.20), Vector3(cos(a) * 0.29, 0.42, sin(a) * 0.29), 0.012, cut)
			for j in 10:
				_hoop(kit, 0.02 + j * 0.043, 0.205 + j * 0.0095, 0.02, cord, j)
			kit.add(_disc(0.21), Transform3D(Basis(), Vector3(0, 0.03, 0)), [cord])
		"wood_rack":
			for x: float in [-0.6, 0.6]:
				for z: float in [-0.22, 0.22]:
					kit.pole(Vector3(x, -0.15, z), Vector3(x * 1.05, 1.05, z), 0.035, bark, cut)
			for z: float in [-0.22, 0.22]:
				for y: float in [0.12, 0.95]:
					kit.pole(Vector3(-0.72, y, z), Vector3(0.72, y, z), 0.03, bark, cut)
			for j in 6:
				for k in 9:
					var x := -0.5 + k * 0.125 + 0.06 * (j % 2)
					kit.pole(Vector3(x, 0.2 + j * 0.105, -0.36), Vector3(x, 0.2 + j * 0.105, 0.36), 0.05, bark, cut)
		"chest":
			for k in 3:
				for z: float in [-0.27, 0.27]:
					kit.board(Vector3(-0.45, 0.11 + k * 0.15, z), Vector3(0.45, 0.11 + k * 0.15, z), Vector2(0.145, 0.03), Vector3.BACK, planks)
				for x: float in [-0.44, 0.44]:
					kit.board(Vector3(x, 0.11 + k * 0.15, -0.26), Vector3(x, 0.11 + k * 0.15, 0.26), Vector2(0.145, 0.03), Vector3.RIGHT, planks)
				kit.board(Vector3(-0.48, 0.52 - absf(k - 1.0) * 0.03, -0.19 + k * 0.19), Vector3(0.48, 0.52 - absf(k - 1.0) * 0.03, -0.19 + k * 0.19), Vector2(0.19, 0.035), Vector3(0, 1, (k - 1.0) * 0.35), planks)
			for x: float in [-0.3, 0.3]:
				kit.board(Vector3(x, 0.02, 0.295), Vector3(x, 0.5, 0.295), Vector2(0.07, 0.02), Vector3.BACK, cut)
			kit.board(Vector3(-0.42, 0.05, 0), Vector3(0.42, 0.05, 0), Vector2(0.5, 0.03), Vector3.UP, planks)
		"workbench":
			for k in 3:
				kit.board(Vector3(-0.85, 0.82, -0.21 + k * 0.21), Vector3(0.85, 0.82, -0.21 + k * 0.21), Vector2(0.205, 0.06), Vector3.UP, planks)
			for x: float in [-0.7, 0.7]:
				for z: float in [-0.24, 0.24]:
					kit.pole(Vector3(x * 1.08, -0.1, z * 1.2), Vector3(x, 0.8, z), 0.05, bark, cut)
				kit.pole(Vector3(x, 0.3, -0.27), Vector3(x, 0.3, 0.27), 0.03, bark, cut)
			kit.pole(Vector3(-0.72, 0.3, 0), Vector3(0.72, 0.3, 0), 0.03, bark, cut)
			kit.stone(Vector3(0.5, 0.89, 0.05), 0.08, 5, grey).stone(Vector3(0.62, 0.88, -0.12), 0.05, 9, grey)
			kit.pole(Vector3(-0.55, 0.88, -0.15), Vector3(-0.1, 0.88, 0.08), 0.03, bark, cut)
		"loom":
			for x: float in [-0.6, 0.6]:
				kit.pole(Vector3(x, -0.2, 0.1), Vector3(x, 1.75, -0.12), 0.04, bark, cut)
			for y: float in [0.3, 1.68]:
				kit.pole(Vector3(-0.75, y, 0.1 - y * 0.12), Vector3(0.75, y, 0.1 - y * 0.12), 0.035, bark, cut)
			for k in 26:
				kit.pole(Vector3(-0.5 + k * 0.04, 0.3, 0.10), Vector3(-0.5 + k * 0.04, 1.68, -0.07), 0.004, cord, null, 1.0)
			kit.board(Vector3(0, 1.0, 0.012), Vector3(0, 1.66, -0.067), Vector2(1.04, 0.012), Vector3.BACK, Landscape.plain(Color(0.62, 0.55, 0.40)))
			kit.pole(Vector3(-0.6, 0.95, 0.03), Vector3(0.6, 0.95, 0.03), 0.018, cut)
		"tanning_frame":
			for x: float in [-0.6, 0.6]:
				kit.pole(Vector3(x, -0.15, 0.12), Vector3(x, 1.7, -0.18), 0.035, bark, cut)
			for y: float in [0.25, 1.6]:
				kit.pole(Vector3(-0.72, y, 0.06 - y * 0.15), Vector3(0.72, y, 0.06 - y * 0.15), 0.032, bark, cut)
			kit.add(_skin(), Transform3D(Basis(Vector3.RIGHT, -0.16), Vector3(0, 0.92, -0.07)), [Landscape.plain(Color(0.50, 0.35, 0.22))])
			for k in 10:
				var a := k * TAU / 10
				var to := Vector3(cos(a) * 0.6, 0.92 + sin(a) * 0.66, -0.07 - sin(a) * 0.11)
				kit.pole(Vector3(cos(a) * 0.42, 0.92 + sin(a) * 0.5, -0.07 - sin(a) * 0.08), to, 0.006, cord)
		"smoking_rack":
			_ring(kit, grey, 9, 0.4, 0.11)
			_cone(kit, bark, cut, 5, 0.14)
			for k in 3:
				var a := k * TAU / 3 + 0.3
				kit.pole(Vector3(cos(a) * 0.8, -0.1, sin(a) * 0.8), Vector3(cos(a) * -0.08, 1.95, sin(a) * -0.08), 0.035, bark, cut)
			for y: float in [0.95, 1.3]:
				var r := 0.8 * (1.0 - y / 2.1) + 0.06
				for k in 3:
					var a := k * TAU / 3 + 0.3
					var b := a + TAU / 3
					kit.pole(Vector3(cos(a) * r, y, sin(a) * r), Vector3(cos(b) * r, y, sin(b) * r), 0.018, bark, cut)
				for k in 5:
					kit.pole(Vector3(-r * 0.75, y + 0.02, -r * 0.5 + k * r * 0.25), Vector3(r * 0.75, y + 0.02, -r * 0.5 + k * r * 0.25), 0.01, cut)
			var haze := _particles(Color(0.45, 0.45, 0.46, 0.14), 0.5, 4.0, 26, false)
			haze.position.y = 0.3
			node.add_child(haze)
		"bed":
			for x: float in [-0.45, 0.45]:
				kit.pole(Vector3(x, 0.1, -1.0), Vector3(x, 0.1, 1.0), 0.06, bark, cut)
			for z: float in [-0.98, 0.98]:
				kit.pole(Vector3(-0.52, 0.12, z), Vector3(0.52, 0.12, z), 0.05, bark, cut)
			var loose := Landscape.plain(Color(0.60, 0.50, 0.33))
			kit.board(Vector3(0, 0.13, -0.95), Vector3(0, 0.13, 0.95), Vector2(0.86, 0.14), Vector3.UP, land.thatch_material(), true)
			for k in 170:
				var at := Vector3(fposmod(k * 0.618, 1.0) * 0.8 - 0.4, 0.205 + 0.02 * sin(k * 2.1), fposmod(k * 0.377, 1.0) * 1.7 - 0.85)
				var way := Vector3(sin(k * 5.3) * 0.12, 0.012 * sin(k * 3.7), 0.16)
				kit.pole(at - way, at + way, 0.006, loose, null, 0.8)
			kit.add(Shapes.stone(0.2, 5, 14), Transform3D(Basis().scaled(Vector3(1.7, 0.55, 0.85)), Vector3(0, 0.25, -0.72)), [Landscape.plain(Color(0.50, 0.44, 0.33))])
		"shelter":
			for x: float in [-1.3, 1.3]:
				kit.pole(Vector3(x, -0.2, 0.6), Vector3(x, 1.9, 0.6), 0.05, cut)
			kit.pole(Vector3(-1.6, 1.85, 0.6), Vector3(1.6, 1.85, 0.6), 0.05, cut)
			for k in 12:
				var x := lerpf(-1.5, 1.5, k / 11.0)
				kit.pole(Vector3(x, 1.95, 0.75), Vector3(x + 0.05 * sin(k * 3.0), -0.1, -1.5), 0.035, cut)
			var ends := Vector3(0, 0, THATCH.y * 0.5)
			Pieces.thatch(kit, thatch() * -ends, thatch() * ends, THATCH.x, land)
	var body := MeshInstance3D.new()
	body.mesh = kit.mesh()
	node.add_child(body)


## Where the thatch of a lean-to lies on its poles.
static func thatch() -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, -atan2(2.05, 2.25)), Vector3(0, 0.98, -0.38))


static func _ring(kit: Kit, grey: Material, count: int, radius: float, size: float) -> void:
	for k in count:
		kit.stone(Vector3(cos(k * TAU / count) * radius, 0.03, sin(k * TAU / count) * radius), size, k, grey)


## Sticks that lean on each other over the embers.
static func _cone(kit: Kit, bark: Material, cut: Material, count: int, radius: float) -> void:
	for k in count:
		var a := k * TAU / count
		kit.pole(Vector3(cos(a), 0, sin(a)) * radius, Vector3(-cos(a) * 0.03, 0.5, -sin(a) * 0.03), 0.028, bark, cut)


static func _hoop(kit: Kit, y: float, radius: float, thick: float, material: Material, turn: int) -> void:
	for k in 14:
		var a := (k + 0.5 * (turn % 2)) * TAU / 14
		var b := a + TAU / 14 * 1.08
		kit.pole(Vector3(cos(a) * radius, y, sin(a) * radius), Vector3(cos(b) * radius, y, sin(b) * radius), thick, material, null, 1.0)


static func _disc(radius: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = 0.03
	mesh.radial_segments = 18
	return mesh


## The outline of a stretched hide.
static func _skin() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim := func(k: int) -> Vector3:
		var a := k * TAU / 40
		# The four legs draw it out into corners.
		var r := 1.0 + 0.22 * pow(absf(sin(2.0 * a)), 3.0) - 0.12 * absf(cos(a * 5.0))
		return Vector3(cos(a) * 0.40 * r, sin(a) * 0.48 * r, 0.0)
	for k in 40:
		for p: Vector3 in [Vector3.ZERO, rim.call(k + 1), rim.call(k)]:
			tool.set_normal(Vector3.BACK)
			tool.set_uv(Vector2(p.x, p.y))
			tool.add_vertex(p)
	return tool.commit()


## Flames, sparks of light and smoke, in one node called "burning".
static func _flames(node: Node3D, _land: Landscape, at: Vector3, size: float, reach: float, smoky: bool) -> void:
	var burning := Node3D.new()
	burning.name = "burning"
	node.add_child(burning)
	burning.position = at
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.55, 0.22)
	light.omni_range = reach
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = 70.0
	light.distance_fade_length = 20.0
	light.position.y = 0.65 if smoky else 0.2
	light.set_script(load("res://scripts/flicker.gd"))
	light.power = 3.0 * sqrt(reach / 16.0) if smoky else 1.4
	light.name = "light"
	burning.add_child(light)
	burning.add_child(_particles(Color(1.0, 0.45, 0.10, 0.75), size, 0.7 if smoky else 0.45, 40 if smoky else 18, true))
	if smoky:
		var smoke := _particles(Color(0.35, 0.35, 0.36, 0.12), 0.6 * size / 0.16, 5.0, 30, false)
		smoke.position.y = 0.75
		burning.add_child(smoke)


static func _particles(color: Color, size: float, life: float, count: int, glow: bool) -> GPUParticles3D:
	var out := GPUParticles3D.new()
	out.amount = count
	out.lifetime = life
	var process := ParticleProcessMaterial.new()
	process.direction = Vector3.UP
	process.spread = 12.0
	process.initial_velocity_min = 0.6
	process.initial_velocity_max = 1.3
	process.gravity = Vector3(0, 0.3, 0)
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = minf(size, 0.4)
	var fade := Curve.new()
	fade.add_point(Vector2(0, 0.6))
	fade.add_point(Vector2(1, 0.0 if glow else 2.2))
	fade.max_value = 3.0
	var texture := CurveTexture.new()
	texture.curve = fade
	process.scale_curve = texture
	var ramp := Gradient.new()
	ramp.set_color(0, color)
	ramp.set_color(1, Color(color, 0.0))
	var shades := GradientTexture1D.new()
	shades.gradient = ramp
	process.color_ramp = shades
	out.process_material = process
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var material := StandardMaterial3D.new()
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	var spot := GradientTexture2D.new()
	spot.fill = GradientTexture2D.FILL_RADIAL
	spot.fill_from = Vector2(0.5, 0.5)
	spot.fill_to = Vector2(1.0, 0.5)
	var soft := Gradient.new()
	soft.set_color(0, Color.WHITE)
	soft.set_color(1, Color(1, 1, 1, 0))
	spot.gradient = soft
	material.albedo_texture = spot
	if glow:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	quad.material = material
	out.draw_pass_1 = quad
	return out
