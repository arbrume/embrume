## The curve of the world, which only the drawing knows of: every place sinks by the square of its
## way to the eye over twice the radius (`horizon.gdshaderinc`). Movement and collisions stay flat.
class_name Horizon

## Radius of the drawn world, in meters, chosen by eye: far more than a globe of its width has.
static var radius := 80000.0
static var eye := Vector3.ZERO

## Beyond this distance the frame may leave out what sinks into it.
const FAR := 6000.0


static func follow(to: Vector3) -> void:
	var passing := absf(to.x - eye.x) > 0.5 * EmbrumeWorld.size().x
	eye = to
	RenderingServer.global_shader_parameter_set("horizon", Vector4(eye.x, float(passing), eye.z, 0.5 / radius))


## How much lower a place is drawn at some meters from the eye.
static func sinking(way: float) -> float:
	return way * way * 0.5 / radius


static func sinking_at(at: Vector3) -> float:
	return sinking(Vector2(at.x - eye.x, at.z - eye.z).length())


## The place of the flat world that lies on the line of sight, a share of the way from `from` to `to`.
static func between(from: Vector3, to: Vector3, share: float) -> Vector3:
	var way := Vector2(to.x - from.x, to.z - from.z).length()
	return from.lerp(to, share) + Vector3.DOWN * sinking(way) * share * (1.0 - share)


## Keeps a node in the picture where it is drawn below its true place: large ones are seen from farther.
static func give_room(node: Node) -> void:
	if node is GeometryInstance3D and not node.get_parent() is EmbrumeForest:
		var size: float = node.get_aabb().size.length()
		var far := minf(size * 700.0, FAR) if size > 0.0 else FAR
		node.extra_cull_margin = maxf(node.extra_cull_margin, sinking(far))
