## Making things, and the things that stand in the world: fires, shelters, boats.
class_name Crafting
extends Node3D

signal said(text: String)

## Width and length of the thatch of a shelter.
const THATCH := Vector2(3.2, 3.05)

var player: Player
var landscape: Landscape
var sky: Sky3D
var woods: Woodcutting
var boats: Array[Boat] = []
var places: Array[Dictionary] = []
## Where the castaway wakes after dying.
var home := Vector3.ZERO


func can_make(recipe: Dictionary) -> String:
	for key: String in recipe.needs:
		if not player.has(key, recipe.needs[key]):
			return "missing: " + Items.ALL[key].name.to_lower()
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
				return "timber nearby: %.1f of %.1f m³" % [sum, recipe.timber]
	if recipe.get("place", "") == "water" and _launch_place() == Vector3.INF:
		return "needs shallow water within 14 m"
	return ""


func make(recipe: Dictionary) -> void:
	var problem := can_make(recipe)
	if problem != "":
		said.emit(recipe.name + ": " + problem)
		return
	for key: String in recipe.needs:
		player.gain(key, -recipe.needs[key])
	match recipe.get("place", ""):
		"":
			player.gain(recipe.key, recipe.makes)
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
	landscape.sounds.chop()
	said.emit("Made: " + recipe.name.to_lower())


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
			if depth > 0.75 and depth < 6.0:
				return Vector3(at.x, 0.4, at.z)
	return Vector3.INF


func launch(kind: String, species: int, at: Vector3, yaw: float) -> Boat:
	var boat := Boat.new()
	add_child(boat)
	boat.setup(kind, species, landscape, sky)
	boat.global_transform = Transform3D(Basis(Vector3.UP, yaw), at)
	boats.append(boat)
	return boat


func boat_near(at: Vector3) -> Boat:
	for boat in boats:
		if boat.global_position.distance_to(at) < Boat.KINDS[boat.kind].length * 0.5 + 1.6:
			return boat
	return null


func put(kind: String, at: Vector3, yaw: float) -> void:
	var node := Node3D.new()
	add_child(node)
	node.global_transform = Transform3D(Basis(Vector3.UP, yaw), at)
	if kind == "campfire":
		_build_fire(node)
	else:
		_build_shelter(node)
		home = at + Basis(Vector3.UP, yaw) * Vector3(0, 0, 1.0)
	places.append({kind = kind, node = node, yaw = yaw})


func _build_fire(node: Node3D) -> void:
	var grey := Landscape.plain(Color(0.42, 0.40, 0.38))
	for k in 9:
		var stone := MeshInstance3D.new()
		stone.mesh = Shapes.stone(0.12, k)
		stone.material_override = grey
		stone.position = Vector3(cos(k * TAU / 9), 0.03, sin(k * TAU / 9)) * Vector3(0.45, 1, 0.45)
		node.add_child(stone)
	for k in 6:
		var stick := MeshInstance3D.new()
		stick.mesh = Shapes.log_mesh(0.7, 0.03, 0.8, landscape.wood_material("cut"), landscape.wood_material("cut"))
		node.add_child(stick)
		stick.position = Vector3(cos(k * TAU / 6) * 0.14, 0.2, sin(k * TAU / 6) * 0.14)
		stick.look_at(node.global_position + Vector3(0, 0.65, 0), Vector3.RIGHT)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.55, 0.22)
	light.omni_range = 16.0
	light.light_energy = 3.0
	light.shadow_enabled = true
	light.position.y = 0.7
	light.set_script(load("res://scripts/flicker.gd"))
	node.add_child(light)
	node.add_child(_particles(Color(1.0, 0.45, 0.10, 0.75), 0.16, 0.7, 40, true))
	var smoke := _particles(Color(0.35, 0.35, 0.36, 0.12), 0.6, 5.0, 30, false)
	smoke.position.y = 0.8
	node.add_child(smoke)


func _particles(color: Color, size: float, life: float, count: int, glow: bool) -> GPUParticles3D:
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
	process.emission_sphere_radius = 0.16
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


func _build_shelter(node: Node3D) -> void:
	var wood := landscape.wood_material("cut")
	var pole := func(a: Vector3, b: Vector3, radius: float) -> void:
		var piece := MeshInstance3D.new()
		piece.mesh = Shapes.log_mesh(a.distance_to(b), radius, 0.85, wood, wood)
		node.add_child(piece)
		piece.look_at_from_position(node.global_transform * ((a + b) * 0.5), node.global_transform * b, node.global_basis.x)
	pole.call(Vector3(-1.3, -0.2, 0.6), Vector3(-1.3, 1.9, 0.6), 0.05)
	pole.call(Vector3(1.3, -0.2, 0.6), Vector3(1.3, 1.9, 0.6), 0.05)
	pole.call(Vector3(-1.6, 1.85, 0.6), Vector3(1.6, 1.85, 0.6), 0.05)
	for k in 12:
		var x := lerpf(-1.5, 1.5, k / 11.0)
		pole.call(Vector3(x, 1.95, 0.75), Vector3(x + 0.05 * sin(k * 3.0), -0.1, -1.5), 0.035)
	var thatch := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = THATCH
	thatch.mesh = plane
	thatch.material_override = landscape.thatch_material()
	thatch.transform = _thatch()
	node.add_child(thatch)


## Heat of the fires at a place, 1 beside one.
func fire_heat(at: Vector3) -> float:
	var heat := 0.0
	for p in places:
		if p.kind == "campfire":
			heat = maxf(heat, 1.0 - smoothstep(1.5, 6.0, p.node.global_position.distance_to(at)))
	return heat


func sheltered(at: Vector3) -> bool:
	return places.any(func(p: Dictionary) -> bool: return p.kind == "shelter" and p.node.global_position.distance_to(at) < 2.3)


## Share of the way between two places before it meets the thatch of a shelter.
func under_roof(from: Vector3, to: Vector3) -> float:
	var free := 1.0
	for p in places:
		if p.kind != "shelter" or p.node.global_position.distance_to(from) > 10.0:
			continue
		var frame: Transform3D = (p.node.global_transform * _thatch()).affine_inverse()
		var a := frame * from
		var b := frame * to
		if a.y * b.y >= 0.0:
			continue
		var share := a.y / (a.y - b.y)
		var at := a.lerp(b, share)
		if absf(at.x) < THATCH.x * 0.5 + 0.1 and absf(at.z) < THATCH.y * 0.5 + 0.1:
			free = minf(free, maxf(share - 0.2 / maxf(from.distance_to(to), 0.2), 0.0))
	return free


## Where the thatch lies on its poles.
func _thatch() -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, -atan2(2.05, 2.25)), Vector3(0, 0.98, -0.38))


## Sleeps to seven in the morning.
func sleep() -> void:
	var slept := fposmod(7.0 - fposmod(sky.hours, 24.0), 24.0)
	if slept < 2.0 or slept > 14.0:
		said.emit("It is not time to sleep.")
		return
	sky.hours += slept
	sky.settle(player.position)
	player.food = maxf(player.food - slept * 1.6, 5.0)
	player.health = minf(player.health + 30.0, 100.0)
	player.stamina = 100.0
	player.warmth = maxf(player.warmth, 55.0)
	player.soaked = 0.0
	said.emit("You slept %d hours." % roundi(slept))
