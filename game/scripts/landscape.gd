## The ground, the forests and the sea of a loaded world.
class_name Landscape
extends Node3D

var world: EmbrumeWorld
var forest := EmbrumeForest.new()
var sea := EmbrumeSea.new()
var ground := Clipmap.new()
var water := Clipmap.new()
var water_material := ShaderMaterial.new()
var sounds := Sounds.new()

var _ground_material := ShaderMaterial.new()
var _materials := {}
var _data := ""


func setup(loaded: EmbrumeWorld, data: String) -> bool:
	world = loaded
	_data = data
	RenderingServer.global_shader_parameter_set("height_map", _keep(world.height_image()))
	RenderingServer.global_shader_parameter_set("ground_map", _keep(world.ground_image()))
	RenderingServer.global_shader_parameter_set("noise_map", _keep(_noise()))
	add_child(forest)
	if not forest.open(world, data + "/flora"):
		return false
	if not _setup_ground(data + "/ground"):
		push_error("no ground textures in %s/ground" % data)
		return false
	water_material.shader = load("res://shaders/sea.gdshader")
	water_material.set_shader_parameter("ripples", ImageTexture.create_from_image(EmbrumeNoise.ripples()))
	add_child(ground)
	add_child(water)
	add_child(Grass.new())
	add_child(sounds)
	_add_streams()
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
	var values := PackedFloat32Array()
	values.resize(512 * 512)
	for k in values.size():
		values[k] = random.randf()
	return Image.create_from_data(512, 512, false, Image.FORMAT_RF, values.to_byte_array())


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
	return true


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


## Dry grass laid on a roof.
func thatch_material() -> Material:
	if not _materials.has("thatch"):
		var material := plain(Color(0.86, 0.78, 0.62), 1.0)
		material.set_shader_parameter("albedo_map", _picture("ground/dry_grass_a"))
		material.set_shader_parameter("repeat", Vector2(1.6, 1.4))
		_materials["thatch"] = material
	return _materials["thatch"]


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
		for k in line.size():
			var p := line[k]
			var ahead := line[mini(k + 1, line.size() - 1)]
			var behind := line[maxi(k - 1, 0)]
			var along := Vector3(ahead.x - behind.x, 0, ahead.z - behind.z).normalized()
			var side := Vector3(-along.z, 0, along.x) * (p.w * 0.5 + 0.8)
			var middle := Vector3(p.x, p.y, p.z)
			if k > 0:
				way += middle.distance_to(Vector3(behind.x, behind.y, behind.z))
			var pair := [middle - side, middle + side, way]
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


## Sets the level of the sounds around: the surf grows with the sea and dies inland.
func listen(eye: Vector3, sky: Sky3D) -> void:
	var near := 0.0
	for k in 8:
		for reach: float in [12.0, 45.0, 110.0]:
			if world.height(eye.x + cos(k * PI / 4) * reach, eye.z + sin(k * PI / 4) * reach) < 0.0:
				near = maxf(near, 1.0 / (1.0 + reach / 30.0))
	var surf := near * clampf(0.25 + sea.significant_height() * 0.5, 0.0, 1.0)
	sounds.ambience(sky.wind.length(), surf, sky.here.rain, sky.under_water)


## Depth of the water over a place, in meters; negative on land.
func depth(x: float, z: float) -> float:
	return -world.height(x, z)


func sea_height(x: float, z: float, time: float) -> float:
	return sea.height(x, z, maxf(depth(x, z), 0.0), time)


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
	ground.follow(eye)
	water.follow(eye)
	forest.follow(eye, -camera.global_basis.z)
	water_material.set_shader_parameter("waves", sea.waves(time))
	water_material.set_shader_parameter("significant", sea.significant_height())
