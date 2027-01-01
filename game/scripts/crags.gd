## The cliffs of the first island: draws their rock and the sand in their caves, and gives the shaders
## the maps of the ground about them. What the rock is to a body is told by `rock`, an `EmbrumeCrag`.
class_name Crags
extends Node3D

## Distance to the middle of a piece at which each level of detail ends, in meters, chosen by eye.
const ENDS: Array[float] = [200.0, 420.0, 1000.0, 0.0]
## Distance at which the sand in the caves is no longer drawn.
const CAVES := 900.0

var rock := EmbrumeCrag.new()
## Whether this world has cliffs.
var there := false

var _kept: Array[Texture2D] = []


func setup(landscape: Landscape) -> void:
	there = rock.open(landscape.world)
	if not there:
		return
	var frame := rock.frame()
	for map: Array in [["crag_ground", rock.ground_image()], ["crag_light", rock.light_image()]]:
		var texture := ImageTexture.create_from_image(map[1])
		_kept.append(texture)
		RenderingServer.global_shader_parameter_set(map[0], texture)
	RenderingServer.global_shader_parameter_set("crag_frame", frame)
	var faces := ShaderMaterial.new()
	faces.shader = load("res://shaders/crag.gdshader")
	var sand: ShaderMaterial = faces.duplicate()
	sand.set_shader_parameter("sand", true)
	for material: ShaderMaterial in [faces, sand]:
		for part: String in ["ground_a", "ground_b", "tile_size", "foliage", "canopy_map", "species_map"]:
			material.set_shader_parameter(part, landscape.ground_parameter(part))
	for piece: Dictionary in rock.pieces():
		var node := MeshInstance3D.new()
		node.mesh = piece.mesh
		node.material_override = sand if piece.level < 0 else faces
		node.visibility_range_end = CAVES if piece.level < 0 else ENDS[piece.level]
		node.visibility_range_begin = ENDS[piece.level - 1] if piece.level > 0 else 0.0
		# The curve of the world draws far pieces lower than they are.
		node.extra_cull_margin = 60.0
		node.add_to_group(Crossing.ADRIFT)
		add_child(node)
		node.position = piece.corner


## 1 along the coast of the cliffs, 0 where the old land begins (`crag_shore` in the shaders).
func along(at: Vector3) -> float:
	if not there:
		return 0.0
	var frame := rock.frame()
	var x := EmbrumeWorld.wrap(at.x - frame.x - 0.5 * frame.z)
	return smoothstep(0.0, 120.0, minf(0.5 * frame.z - absf(x), 0.5 * frame.w - absf(at.z - frame.y - 0.5 * frame.w)))
