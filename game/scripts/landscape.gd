## The ground, the forests and the sea of a loaded world.
class_name Landscape
extends Node3D

## Length over which a stream widens from its source, in meters, chosen by eye.
const SPRING := 9.0

var world: EmbrumeWorld
var forest := EmbrumeForest.new()
var sea := EmbrumeSea.new()
var ground := Clipmap.new()
var water := Clipmap.new()
var water_material := ShaderMaterial.new()
var sounds := Sounds.new()
var ice := Ice.new()
var cave := Cave.new()
var landmarks := Landmarks.new()
var crags := Crags.new()
## Time of the waves that are drawn.
var sea_time := 0.0

var _ground_material := ShaderMaterial.new()
var _materials := {}
var _data := ""
var _grass := Grass.new()
var _streams: Node3D
## Values of the noise texture, for what is told of the ground without the shaders.
var _dice := PackedFloat32Array()


func setup(loaded: EmbrumeWorld, data: String) -> bool:
	world = loaded
	_data = data
	RenderingServer.global_shader_parameter_set("height_map", _keep(world.height_image()))
	RenderingServer.global_shader_parameter_set("ground_map", _keep(world.ground_image()))
	RenderingServer.global_shader_parameter_set("noise_map", _keep(_noise()))
	# The farthest tiles of trees are drawn this much below their true place.
	forest.sinking = Horizon.sinking(3500.0)
	add_child(forest)
	if not forest.open(world, data + "/flora"):
		return false
	if not _setup_ground(data + "/ground"):
		push_error("no ground textures in %s/ground" % data)
		return false
	water_material.shader = load("res://shaders/sea.gdshader")
	water_material.set_shader_parameter("currents", EmbrumeWorld.currents(129))
	water_material.set_shader_parameter("ripples", ImageTexture.create_from_image(EmbrumeNoise.ripples()))
	add_child(ground)
	add_child(water)
	add_child(_grass)
	add_child(sounds)
	add_child(ice)
	add_child(cave)
	_add_streams()
	ice.setup(self)
	add_child(landmarks)
	landmarks.setup(self)
	add_child(crags)
	crags.setup(self)
	ground.setup(_ground_material, 10, 0.5, true)
	water.setup(water_material, 11, 0.25, false)
	return true


## The textures of global parameters are not counted by the renderer: this node holds them.
var _kept: Array[Texture2D] = []


func _keep(image: Image) -> Texture2D:
	var texture := ImageTexture.create_from_image(image)
	_kept.append(texture)
	return texture


## Independent random values, 512 a side (`value_noise` in the shaders).
func _noise() -> Image:
	var random := RandomNumberGenerator.new()
	random.seed = world.seed()
	_dice.resize(512 * 512)
	for k in _dice.size():
		_dice[k] = random.randf()
	return Image.create_from_data(512, 512, false, Image.FORMAT_RF, _dice.to_byte_array())


## `value_noise` of the shaders.
func _value_noise(p: Vector2) -> float:
	var i := Vector2i(p.floor())
	var f := p - p.floor()
	f = f * f * (Vector2(3, 3) - 2.0 * f)
	var read := func(x: int, y: int) -> float: return _dice[posmod(i.y + y, 512) * 512 + posmod(i.x + x, 512)]
	return lerpf(lerpf(read.call(0, 0), read.call(1, 0), f.x), lerpf(read.call(0, 1), read.call(1, 1), f.x), f.y)


## `fractal` of the shaders.
func _fractal(p: Vector2) -> float:
	return (0.5 * _value_noise(p) + 0.27 * _value_noise(p * 2.03 + Vector2(17.1, 17.1))
			+ 0.15 * _value_noise(p * 4.1 + Vector2(5.3, 5.3)) + 0.08 * _value_noise(p * 8.3 + Vector2(1.7, 1.7)))


func _setup_ground(folder: String) -> bool:
	var layers: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder + "/ground.json"))
	if not layers is Array:
		return false
	var material := _ground_material
	material.shader = load("res://shaders/terrain.gdshader")
	for suffix: String in ["a", "b"]:
		var images: Array[Image] = []
		images.resize(layers.size())
		var read := func(k: int) -> void:
			var image := Image.load_from_file("%s/%s_%s.png" % [folder, layers[k].name, suffix])
			image.generate_mipmaps()
			images[k] = image
		WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(read, layers.size()))
		var array := Texture2DArray.new()
		array.create_from_images(images)
		material.set_shader_parameter("ground_" + suffix, array)
	var sizes := PackedFloat32Array()
	for layer: Dictionary in layers:
		sizes.append(layer.size)
	material.set_shader_parameter("tile_size", sizes)
	var colors := forest.colors()
	colors.resize(48)
	material.set_shader_parameter("foliage", colors)
	var canopy := ImageTexture.create_from_image(world.canopy_image())
	material.set_shader_parameter("canopy_map", canopy)
	material.set_shader_parameter("species_map", canopy)
	water_material.set_shader_parameter("canopy_map", canopy)
	return true


## A parameter of the material of the ground, for what shares its textures.
func ground_parameter(name: String) -> Variant:
	return _ground_material.get_shader_parameter(name)


## A plain material in the light of the place it stands in (`object.gdshader`).
static func plain(color: Color, roughness := 0.95) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/object.gdshader")
	var linear := color.srgb_to_linear()
	material.set_shader_parameter("base_color", Vector3(linear.r, linear.g, linear.b))
	material.set_shader_parameter("base_roughness", roughness)
	return material


## The same with the colours of the vertices.
static func painted(roughness := 0.8) -> ShaderMaterial:
	var material := plain(Color.WHITE, roughness)
	material.set_shader_parameter("vertex_colors", true)
	return material


## Bark of a species, as Arbrume textures it, for logs.
func bark_material(species: int) -> Material:
	var key := "bark%d" % species
	if not _materials.has(key):
		var material := plain(Color.WHITE)
		var source := forest.bark(species)
		if source:
			material.set_shader_parameter("albedo_map", source.get_shader_parameter("albedo_map"))
			material.set_shader_parameter("base_color", source.get_shader_parameter("base_color"))
			if source.get_shader_parameter("has_normal"):
				material.set_shader_parameter("normal_map", source.get_shader_parameter("normal_map"))
		_materials[key] = material
	return _materials[key]


## Sawn or hewn wood: "planks" or "cut".
func wood_material(kind: String) -> Material:
	if not _materials.has(kind):
		var tint := Color(0.86, 0.72, 0.56) if kind == "cut" else Color(0.88, 0.80, 0.70)
		var material := plain(tint, 1.0)
		for part: String in ["color", "normal", "rough"]:
			material.set_shader_parameter({color = "albedo_map", normal = "normal_map", rough = "rough_map"}[part], _picture("wood/%s_%s" % [kind, part]))
		_materials[kind] = material
	return _materials[kind]


## Straw laid on roofs and beds.
func thatch_material() -> Material:
	if not _materials.has("thatch"):
		var material := ShaderMaterial.new()
		material.shader = load("res://shaders/thatch.gdshader")
		_materials["thatch"] = material
	return _materials["thatch"]


## Rock of the cave, with the pictures and in the light of the hills.
func rock_material() -> Material:
	if not _materials.has("rock"):
		var material := ShaderMaterial.new()
		material.shader = load("res://shaders/cave.gdshader")
		for key: String in ["ground_a", "ground_b", "tile_size"]:
			material.set_shader_parameter(key, _ground_material.get_shader_parameter(key))
		_materials["rock"] = material
	return _materials["rock"]


## The same rock, of boulders on the hill.
func boulder_material() -> Material:
	if not _materials.has("boulder"):
		_materials["boulder"] = rock_material().duplicate()
		_materials["boulder"].set_shader_parameter("loose", true)
	return _materials["boulder"]


func _picture(path: String) -> Texture2D:
	var image := Image.load_from_file("%s/%s.png" % [_data, path])
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## Ribbons of water along the streams.
func _add_streams() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for line in world.streams():
		var way := 0.0
		var before := []
		var shores := world.shores(line)
		for k in line.size():
			var p := line[k]
			var ahead := line[mini(k + 1, line.size() - 1)]
			var behind := line[maxi(k - 1, 0)]
			var along := Vector3(ahead.x - behind.x, 0, ahead.z - behind.z).normalized()
			var middle := Vector3(p.x, p.y, p.z)
			if k > 0:
				way += middle.distance_to(Vector3(behind.x, behind.y, behind.z))
			# A spring widens over its first meters.
			var side := Vector3(-along.z, 0, along.x) * clampf(way / SPRING, 0.05, 1.0)
			var pair := [middle - side * shores[k].x, middle + side * shores[k].y, way]
			if k > 0:
				for c: Array in [[before[0], 0.0, before[2]], [before[1], 1.0, before[2]], [pair[0], 0.0, way], [before[1], 1.0, before[2]], [pair[1], 1.0, way], [pair[0], 0.0, way]]:
					tool.set_normal(Vector3.UP)
					tool.set_uv(Vector2(c[1], c[2]))
					tool.set_uv2(Vector2(clampf((behind.y - p.y) / maxf(middle.distance_to(Vector3(behind.x, behind.y, behind.z)), 0.1), 0.0, 1.0), p.w))
					tool.add_vertex(c[0])
			before = pair
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/stream.gdshader")
	material.set_shader_parameter("ripples", water_material.get_shader_parameter("ripples"))
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	_streams = node


## Height of the ground for somebody at a place: the floor of the cave in it, what is under their feet
## about the cliffs, else the land.
func ground_at(at: Vector3) -> float:
	if crags.rock.holds(at):
		return crags.rock.floor(at)
	return cave.rock.floor(at) if cave.holds(at) else world.height(at.x, at.z)


## Upward direction of that ground.
func slant(at: Vector3) -> Vector3:
	if crags.rock.holds(at):
		return crags.rock.up(at)
	return land_at(at).normal(at.x, at.z)


## What tells the `height(x, z)` and the `normal(x, z)` of the ground about a place.
func land_at(at: Vector3) -> RefCounted:
	return cave.rock if cave.holds(at) else world


## Where a walker at a place comes to stand, on or beside what lies there.
func rest(at: Vector3) -> Vector3:
	if cave.holds(at):
		return Vector3(at.x, cave.rock.floor(at), at.z)
	if crags.rock.holds(at):
		var floor := crags.rock.floor(at)
		# What lies on the top is not in the way of who is under it, nor beside a face.
		if absf(world.height(at.x, at.z) - floor) > 0.6 or forest.under(at) == "":
			return Vector3(at.x, floor, at.z)
	return forest.stand(at)


## Whether a place is in the ground or closer to it than `margin` meters.
func buried(at: Vector3, margin := 0.0) -> bool:
	if crags.rock.holds(at):
		return crags.rock.clearance(at) < margin
	return cave.rock.clearance(at) < margin if cave.near(at) else at.y < world.height(at.x, at.z) + margin


## Shows or hides all that cannot be seen from within the hill.
func show_open(shown: bool) -> void:
	for part: Node3D in [crags, forest, ground, water, _grass, _streams, ice]:
		part.visible = shown


## What a foot at `at` comes down on: the second half of the name of a sheet of steps. The ground
## is told as `terrain.gdshader` paints it.
func footing(at: Vector3) -> String:
	if cave.holds(at):
		return "stone" if _value_noise(Vector2(at.x, at.z) / 2.1) > 0.35 else "gravel"
	# No sheet is of steps on wood: those on stone, as hard, stand for stumps and trunks too.
	if forest.under(at) != "":
		return "stone"
	if ice.top(at) > -INF:
		return "snow"
	var crag := crags.rock.holds(at)
	var y := crags.rock.floor(at) if crag else world.height(at.x, at.z)
	if y < 0.02:
		return "water"
	if crag:
		return "sand" if crags.rock.is_sand(at) else "stone"
	# Mean temperature, moisture, light under the trees, wetness.
	var ground := world.ground(at.x, at.z)
	var steep := _slope(at)
	if ground.w > 14.5:
		return "water"
	if ground.w > 12.5:
		return "gravel"
	if ground.x < 0.0 and steep < 0.33:
		return "snow"
	if steep > 0.27:
		return "stone"
	if steep > 0.18 and ground.z > 0.5:
		return "gravel"
	# Halfway through the `beach` and the `stony` of the shader: sand in the bays, pebbles on open coasts.
	var place := Vector2(at.x, at.z)
	var shore := crags.along(at)
	if y + (_fractal(place / 6.3 + Vector2(40, 40)) - 0.5) * 1.2 < 2.35:
		return "gravel" if _fractal(place / 420.0) + steep * 1.5 - 0.5 * shore > 0.56 else "sand"
	if ground.w > 8.7:
		return "mud"
	if ground.z < 0.55:
		return "needles" if ground.x < 8.5 else "litter"
	return "sand" if ground.y < 0.16 and ground.x > 21.0 else "grass"


## One minus the vertical part of the normal, over the 3 m that the shader takes.
func _slope(at: Vector3) -> float:
	var dx := world.height(at.x + 3.0, at.z) - world.height(at.x - 3.0, at.z)
	var dz := world.height(at.x, at.z + 3.0) - world.height(at.x, at.z - 3.0)
	return 1.0 - Vector3(-dx, 6.0, -dz).normalized().y


## Share of the ring points at `reach` meters around where `there` holds.
func _around(eye: Vector3, reach: float, there: Callable) -> float:
	var count := 0
	for k in 8:
		count += int(there.call(eye.x + cos(k * PI / 4) * reach, eye.z + sin(k * PI / 4) * reach))
	return count / 8.0


var _here := {}
var _look := 0.0


## Sets the sounds around: the surf grows with the sea and dies inland, streams and trees are
## heard close by, birds and crickets keep their hours and climates.
func listen(delta: float, eye: Vector3, sky: Sky3D) -> void:
	_look -= delta
	if _look <= 0.0:
		_look = 0.25
		var sea_near := 0.0
		var stream_near := 0.0
		for reach: float in [12.0, 45.0, 110.0]:
			if _around(eye, reach, func(x: float, z: float) -> bool: return world.height(x, z) < 0.0) > 0.0:
				sea_near = maxf(sea_near, 1.0 / (1.0 + reach / 30.0))
		for reach: float in [0.0, 5.0, 11.0, 20.0, 34.0]:
			if _around(eye, reach, func(x: float, z: float) -> bool: return world.ground(x, z).w > 19.5) > 0.0:
				stream_near = maxf(stream_near, 1.0 / (1.0 + pow(reach / 7.0, 2.0)))
		var ground := world.ground(eye.x, eye.z)
		var up := world.height(eye.x, eye.z)
		_here.surf = sea_near * clampf(0.25 + sea.significant_height() * 0.5, 0.0, 1.0)
		_here.stream = stream_near
		_here.land = float(up > 0.5) * smoothstep(60.0, 15.0, eye.y - up)
		_here.trees = smoothstep(0.95, 0.5, ground.z) * _here.land
		_here.air = ground.x
	_here.wind = sky.wind.length()
	_here.rain = sky.here.rain
	_here.muffled = sky.under_water
	_here.day = sky.day_light()
	_here.dawn = 0.5 + smoothstep(4.0, 0.0, absf(fposmod(sky.hours, 24.0) - 6.5)) + 0.5 * smoothstep(3.0, 0.0, absf(fposmod(sky.hours, 24.0) - 19.0))
	var heard := _here.duplicate()
	for key: String in ["surf", "stream", "wind", "rain", "land", "trees"]:
		heard[key] *= cave.openness(eye)
	sounds.ambience(heard)
	sounds.birds(delta, eye, heard)


## Depth of the water over a place, in meters; negative on land.
func depth(x: float, z: float) -> float:
	return -world.bed(x, z)


## Current of the water over a place, in meters per second.
func current(at: Vector3) -> Vector3:
	return Vector3(world.current(at.x, at.z), 0, 0)


func sea_height(x: float, z: float, time: float) -> float:
	return sea.height(x, z, world.felt_depth(x, z), time)


## Keeps the sea out of the nearest hulls (`HULLS` of the shader).
func dry(boats: Array[Boat], eye: Vector3) -> void:
	var hulls := boats.filter(func(b: Boat) -> bool: return b.kind != "raft" and b.global_position.distance_to(eye) < 400.0)
	hulls.sort_custom(func(a: Boat, b: Boat) -> bool: return a.global_position.distance_squared_to(eye) < b.global_position.distance_squared_to(eye))
	hulls.resize(mini(hulls.size(), 8))
	water_material.set_shader_parameter("hull_count", hulls.size())
	if hulls.is_empty():
		return
	water_material.set_shader_parameter("hull_frames", hulls.map(func(b: Boat) -> Projection: return Projection(b.global_transform.affine_inverse())))
	water_material.set_shader_parameter("hull_sizes", PackedVector3Array(hulls.map(func(b: Boat) -> Vector3:
		var k: Dictionary = Boat.KINDS[b.kind]
		return Vector3(k.length, k.beam, k.depth))))


func follow(camera: Camera3D, time: float) -> void:
	var eye := camera.global_position
	Horizon.follow(eye)
	ground.follow(eye)
	water.follow(eye)
	forest.follow(eye, -camera.global_basis.z)
	sea_time = time
	ice.follow(eye, time)
	water_material.set_shader_parameter("waves", sea.waves(time))
	water_material.set_shader_parameter("significant", sea.significant_height())
	# Close to the run-up of Stockdon and others (2006) on a beach of 1 in 12, with a little swell.
	RenderingServer.global_shader_parameter_set("run_up", minf(0.16 + 0.38 * sea.significant_height(), 1.0))
