## The ground, the forests and the sea of a loaded world.
class_name Landscape
extends Node3D

var world: RiveWorld
var forest := RiveForest.new()
var sea := RiveSea.new()
var ground := Clipmap.new()
var water := Clipmap.new()
var water_material := ShaderMaterial.new()

var _ground_material := ShaderMaterial.new()


func setup(loaded: RiveWorld, data: String) -> bool:
	world = loaded
	RenderingServer.global_shader_parameter_set("height_map", _keep(world.height_image()))
	RenderingServer.global_shader_parameter_set("ground_map", _keep(world.ground_image()))
	add_child(forest)
	if not forest.open(world, data + "/flora"):
		return false
	_setup_ground(data + "/ground")
	water_material.shader = load("res://shaders/sea.gdshader")
	water_material.set_shader_parameter("ripples", ImageTexture.create_from_image(RiveNoise.ripples()))
	add_child(ground)
	add_child(water)
	ground.setup(_ground_material, 8, 0.5, true)
	water.setup(water_material, 11, 0.25, false)
	return true


## The textures of global parameters are not counted by the renderer: this node holds them.
var _kept: Array[Texture2D] = []


func _keep(image: Image) -> Texture2D:
	var texture := ImageTexture.create_from_image(image)
	_kept.append(texture)
	return texture


func _setup_ground(folder: String) -> void:
	var layers: Array = JSON.parse_string(FileAccess.get_file_as_string(folder + "/ground.json"))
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


## Depth of the water over a place, in meters; negative on land.
func depth(x: float, z: float) -> float:
	return -world.height(x, z)


func sea_height(x: float, z: float, time: float) -> float:
	return sea.height(x, z, maxf(depth(x, z), 0.0), time)


func follow(camera: Camera3D, time: float) -> void:
	var eye := camera.global_position
	ground.follow(eye)
	water.follow(eye)
	forest.follow(eye, -camera.global_basis.z)
	water_material.set_shader_parameter("waves", sea.waves(time))
	water_material.set_shader_parameter("significant", sea.significant_height())
