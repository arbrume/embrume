## What improves a boat for good: tar in her seams, a storm sail, a pennant. The numbers are used by
## `Seaworthy` and `Boat`.
class_name Fitting

## Share of the harm of steep seas that a tarred hull still takes, and of the water that leaks in.
const TARRED := 0.35
const TIGHT := 0.4
## Wind that a storm sail stands, times that of a plain one, and degrees that it points higher.
const STRONG := 1.75
const CLOSER := 7.0


## The boat close by that a recipe would improve, or null.
static func fits(recipe: Dictionary, crafting: Crafting) -> Boat:
	for boat in crafting.boats:
		if boat.kind in recipe.boats and not boat.fits.has(recipe.key) and boat.global_position.distance_to(crafting.player.position) < Boat.KINDS[boat.kind].length * 0.5 + 4.0:
			return boat
	return null


static func fit(boat: Boat, what: String) -> void:
	if boat.fits.has(what):
		return
	boat.fits[what] = true
	match what:
		"tar_hull":
			var tarred := boat.landscape.wood_material("planks").duplicate() as ShaderMaterial
			tarred.set_shader_parameter("base_color", Vector3(0.10, 0.075, 0.055))
			tarred.set_shader_parameter("base_roughness", 0.55)
			boat.shell.material_override = tarred
			boat.hull = 0.0
		"storm_sail":
			boat.cloth.set_shader_parameter("proofed", 1.0)
			boat.tear = 0.0
		"pennant":
			boat.add_child(_pennant(boat))


static func _pennant(boat: Boat) -> MeshInstance3D:
	var k: Dictionary = Boat.KINDS[boat.kind]
	var tall: float = k.mast + 0.1 if k.sail > 0.0 else 1.5
	var at := Vector3(0, tall, -0.3 if k.sail > 0.0 else k.length * 0.42)
	var kit := Kit.new().pole(at + Vector3(0, -0.5 if k.sail > 0.0 else -1.2, 0), at + Vector3(0, 0.75, 0), 0.02, boat.landscape.wood_material("cut"))
	var red := Landscape.plain(Color(0.68, 0.07, 0.05))
	for j in 6:
		var a := at + Vector3(0.03 * sin(j * 1.4), 0.6 - 0.02 * j, 0.22 * j)
		var b := at + Vector3(0.03 * sin((j + 1) * 1.4), 0.6 - 0.02 * (j + 1), 0.22 * (j + 1.05))
		kit.board(a, b, Vector2(0.30 - 0.045 * j, 0.008), Vector3.RIGHT, red)
	var node := MeshInstance3D.new()
	node.mesh = kit.mesh()
	return node
