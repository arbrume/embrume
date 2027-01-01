## A raft, a dugout or a sailing boat: a rigid body on the waves.
##
## The hull is cut into columns. Each is pushed up by the water it displaces, so the draught,
## the trim and the roll follow from the wood, the load and the sea.
class_name Boat
extends RigidBody3D

signal said(text: String)

const WATER := 1025.0
const AIR := 1.22
const GRAVITY := 9.81

## Length, beam, depth, sail area (square meters), height of the sail's center and keel area.
const KINDS := {
	"raft": {name = "Raft", length = 4.2, beam = 2.5, depth = 0.34, sail = 8.0, mast = 3.4, keel = 0.35, close = 95.0, drag = 0.42, wood = 2.2},
	"dugout": {name = "Dugout canoe", length = 5.6, beam = 0.86, depth = 0.55, sail = 0.0, mast = 0.0, keel = 0.45, close = 180.0, drag = 0.07, wood = 0.45},
	"karve": {name = "Sailing boat", length = 8.4, beam = 2.3, depth = 1.0, sail = 22.0, mast = 6.8, keel = 2.4, close = 52.0, drag = 0.055, wood = 1.9},
}

## Share of its speed through the water that a hull loses in a second, besides its drag.
const EASE := 0.1

var kind := "raft"
var species := 0
var landscape: Landscape
var sky: Sky3D
## Sail set, from furled to full; rudder from -1 (port) to 1; paddling from -1 to 1.
var sail := 0.0
var rudder := 0.0
var paddle := 0.0
## Whether someone pulls the sail up.
var hauling := false
var load_mass := 0.0
var time := 0.0
## Water shipped over the rail, in kilograms.
var bilge := 0.0
## Harm to the hull and to the sail, from 0 to 1 (`Seaworthy`).
var hull := 0.0
var tear := 0.0
## Whether an anchor is aboard, and where it lies on the ground, or null.
var stone := false
var anchor: Variant = null
## What improves her for good (`Fitting`), by name.
var fits := {}
## The planks of the hull and the cloth of the sail.
var shell: MeshInstance3D
var cloth: ShaderMaterial
## The keel touches the ground.
var aground := false

var _columns: Array[Dictionary] = []
var _sail_node: Node3D
var _dry_mass := 0.0
## The current that carries the hull.
var _stream := Vector3.ZERO
var _rode: MeshInstance3D


func setup(which: String, wood: int, land: Landscape, air: Sky3D) -> void:
	kind = which
	species = wood
	add_to_group(Crossing.ADRIFT)
	add_to_group("boats")
	landscape = land
	sky = air
	var k: Dictionary = KINDS[kind]
	var plant := landscape.world.species(species)
	# Freshly felled logs float low; planks have had time to dry.
	var density: float = plant.green if kind == "raft" else plant.dry
	# The sailing boat carries stones under her floor, which keep her low and upright.
	_dry_mass = density * k.wood + (2400.0 if kind == "karve" else 15.0)
	mass = _dry_mass
	center_of_mass_mode = CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, k.depth * (0.5 if kind == "raft" else 0.32), 0)
	var l: float = k.length
	var b: float = k.beam
	inertia = Vector3(l * l + 1.0, l * l + b * b, b * b + 1.0) * mass / 12.0
	gravity_scale = 0.0
	# The default damping of the engine would hold a hull still against the current.
	linear_damp_mode = DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp = 0.0
	can_sleep = false
	collision_layer = 0
	collision_mask = 0
	_cut_columns(k)
	_build(k)


func _cut_columns(k: Dictionary) -> void:
	var along := 9
	var across := 5
	for i in along:
		for j in across:
			var t := (i + 0.5) / along * 2.0 - 1.0
			var u := (j + 0.5) / across * 2.0 - 1.0
			var area: float = k.length / along * k.beam / across
			var column := {at = Vector3(u * k.beam * 0.5, 0, -t * k.length * 0.5), area = area, top = k.depth}
			if kind == "raft":
				# Round logs leave a fifth of their box empty.
				column.area *= 0.785
			else:
				var s := Shapes.hull_section(t, k.beam, k.depth)
				var side := absf(column.at.x) / maxf(s.x, 0.01)
				if side >= 1.12:
					continue
				column.at.y = lerpf(s.y, s.z, pow(minf(side, 1.0), 3.4))
				column.top = s.z
			_columns.append(column)


func _build(k: Dictionary) -> void:
	var bark := landscape.bark_material(species)
	var wood := landscape.wood_material("planks")
	var cut := landscape.wood_material("cut")
	if kind == "raft":
		var count := 7
		var radius: float = k.beam / count * 0.5
		for n in count:
			var piece := MeshInstance3D.new()
			piece.mesh = Shapes.log_mesh(k.length + 0.3 * sin(n * 2.3), radius, 0.92, bark, cut)
			piece.position = Vector3((n - 3) * radius * 2.0, radius, 0.1 * sin(n * 5.1))
			add_child(piece)
		for z: float in [-1.5, 0.0, 1.5]:
			var beam := MeshInstance3D.new()
			beam.mesh = Shapes.log_mesh(k.beam * 1.02, 0.07, 0.95, bark, cut)
			beam.position = Vector3(0, radius * 2.0 + 0.05, z)
			beam.rotation.y = PI / 2
			add_child(beam)
	else:
		shell = MeshInstance3D.new()
		shell.mesh = Shapes.hull(k.length, k.beam, k.depth, 0.06 if kind == "dugout" else 0.045)
		shell.material_override = wood if kind == "karve" else cut
		add_child(shell)
		var seats: Array = [-1.4, 0.9] if kind == "dugout" else [-2.6, -1.2, 0.9, 2.3]
		for z: float in seats:
			var s := Shapes.hull_section(-z / (k.length * 0.5), k.beam, k.depth)
			var bench := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(s.x * 1.92, 0.045, 0.24)
			bench.mesh = box
			bench.material_override = wood
			bench.position = Vector3(0, k.depth * 0.66, z)
			add_child(bench)
	if k.sail > 0.0:
		_rig(k, wood)


func _rig(k: Dictionary, wood: Material) -> void:
	var mast := MeshInstance3D.new()
	mast.mesh = Shapes.rod(k.mast, 0.055 + 0.004 * k.sail)
	mast.material_override = wood
	mast.position = Vector3(0, k.mast * 0.5, -0.3)
	add_child(mast)
	_sail_node = Node3D.new()
	_sail_node.position = Vector3(0, k.mast * 0.96, -0.3)
	add_child(_sail_node)
	var width := sqrt(k.sail * 1.12)
	var yard := MeshInstance3D.new()
	yard.mesh = Shapes.rod(width * 1.06, 0.045)
	yard.material_override = wood
	yard.rotation.z = PI / 2
	_sail_node.add_child(yard)
	var canvas := MeshInstance3D.new()
	canvas.mesh = Shapes.sail()
	cloth = ShaderMaterial.new()
	cloth.shader = load("res://shaders/sail.gdshader")
	cloth.set_shader_parameter("size", Vector2(width, k.sail / width))
	canvas.material_override = cloth
	canvas.custom_aabb = AABB(Vector3(-5, -8, -4), Vector3(10, 9, 8))
	_sail_node.add_child(canvas)


## Somebody is aboard.
func crewed() -> bool:
	return load_mass > 0.0


## Lets the anchor down at a place, or takes it up with null.
func drop(at: Variant) -> void:
	anchor = at
	if at == null:
		if _rode:
			_rode.queue_free()
			_rode = null
	elif _rode == null:
		_rode = MeshInstance3D.new()
		_rode.mesh = Shapes.rod(1.0, 0.018)
		_rode.material_override = Landscape.plain(Color(0.45, 0.36, 0.22))
		_rode.top_level = true
		add_child(_rode)


func _process(_delta: float) -> void:
	if _rode:
		var k: Dictionary = KINDS[kind]
		var bow := global_transform * Vector3(0, k.depth * (1.0 if kind == "raft" else 1.6), -k.length * 0.47)
		var way := Crossing.nearest(anchor, bow) - bow
		_rode.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, way.normalized())).scaled_local(Vector3(1, way.length(), 1)), bow + way * 0.5)


## Apparent wind in the plane of the sea: that of the air less that of the boat.
func apparent_wind() -> Vector2:
	return sky.wind - Vector2(linear_velocity.x, linear_velocity.z)


## Angle between the bow and where the wind comes from, in degrees, from 0 to 180.
func wind_angle() -> float:
	var bow := -global_basis.z
	return rad_to_deg(absf(Vector2(bow.x, bow.z).angle_to(-apparent_wind())))


## Over the ground: the current counts.
func speed_knots() -> float:
	return Vector2(linear_velocity.x, linear_velocity.z).length() * 1.944


func deck_height() -> float:
	return KINDS[kind].depth if kind == "raft" else 0.16


func _physics_process(delta: float) -> void:
	if landscape == null:
		return
	mass = _dry_mass + bilge + load_mass
	apply_central_force(Vector3.DOWN * mass * GRAVITY)
	_stream = landscape.current(global_position)
	var wet := _float(delta)
	landscape.ice.stop(self)
	_resist(wet)
	_steer(wet)
	for other: Boat in get_tree().get_nodes_in_group("boats"):
		var touch := Contacts.between(self, other) if other != self else {}
		if not touch.is_empty():
			apply_force(touch.force, touch.arm)
	_sail(delta)
	Seaworthy.work(self, wet, delta)


## Pushes each column up; returns the share of the hull in the water.
func _float(delta: float) -> float:
	var frame := global_transform
	var wet := 0.0
	var shipped := 0.0
	for c in _columns:
		var bottom: Vector3 = frame * (c.at as Vector3)
		var ground := landscape.world.bed(bottom.x, bottom.z)
		var rock := landscape.crags.rock
		var by_rock := rock.holds(bottom)
		if by_rock:
			# Flat rock under the keel, not the top of a ledge at the side.
			ground = maxf(ground, minf(rock.floor(bottom), ground + 0.8))
		var level := landscape.sea.height(bottom.x, bottom.z, landscape.world.felt_depth(bottom.x, bottom.z), time)
		var arm := bottom - global_position
		var speed := linear_velocity + angular_velocity.cross(arm)
		var height: float = c.top - c.at.y
		var under := clampf(level - bottom.y, 0.0, height)
		if under > 0.0:
			wet += under / height / _columns.size()
			# Logs that came loose from a raft bear her no more.
			var lift: float = WATER * GRAVITY * c.area * under * (1.0 - 0.15 * hull if kind == "raft" else 1.0)
			var slam: float = -speed.y * absf(speed.y) * WATER * 0.5 * c.area - speed.y * 900.0 * c.area
			apply_force(Vector3.UP * (lift + slam), arm)
			if kind != "raft" and level > bottom.y + height + 0.05:
				shipped += (level - bottom.y - height) * c.area * 160.0 * delta
		if bottom.y < ground:
			# The keel on the sand: a stiff spring, and friction.
			var push: float = minf((ground - bottom.y) * mass * 26.0, mass * 30.0) / 6.0
			apply_force(Vector3.UP * push - speed * mass * 0.35 + Vector3.DOWN * speed.y * mass * 0.5, arm)
		if by_rock:
			# Rock at the side: as stiff as the sand, but never so hard that it throws the boat.
			var off := rock.push(bottom + Vector3.UP * height * 0.6, 0.2)
			if off != Vector3.ZERO:
				apply_force(off.normalized() * minf(off.length() * 26.0, 8.0) * mass / 6.0 - Vector3(speed.x, 0, speed.z) * mass * 0.35, arm)
	# The crew bails without being asked.
	bilge = clampf(bilge + shipped - 9.0 * delta, 0.0, _dry_mass * 1.4)
	return wet


func _resist(wet: float) -> void:
	var k: Dictionary = KINDS[kind]
	apply_central_force((_stream - linear_velocity) * mass * EASE)
	var v := global_basis.inverse() * (linear_velocity - _stream)
	var ahead := -v.z
	var section: float = k.beam * k.depth * 0.45
	var forward: float = -0.5 * WATER * k.drag * section * ahead * absf(ahead) - 14.0 * ahead
	# Waves of its own making hold a hull near its hull speed (Froude number 0.4).
	var hull_speed := 0.4 * sqrt(GRAVITY * k.length)
	forward *= 1.0 + 3.0 * pow(maxf(absf(ahead) / hull_speed - 0.8, 0.0), 2.0) * 6.0
	var lateral: float = -0.5 * WATER * 1.1 * (k.keel + k.length * k.depth * 0.22) * v.x * absf(v.x) - 60.0 * v.x
	apply_central_force(global_basis * Vector3(lateral, 0, -forward) * minf(wet * 2.5, 1.0))
	var w := global_basis.inverse() * angular_velocity
	var turn: float = -0.5 * WATER * k.depth * 0.5 * pow(k.length, 4.0) / 32.0 * w.y * absf(w.y) - mass * k.length * 0.35 * w.y
	var roll: float = -mass * k.beam * k.beam * 0.55 * w.z
	var pitch: float = -mass * k.length * k.length * 0.12 * w.x
	apply_torque(global_basis * Vector3(pitch, turn, roll) * minf(wet * 2.5, 1.0))


func _steer(wet: float) -> void:
	if wet <= 0.01:
		return
	var k: Dictionary = KINDS[kind]
	var ahead := -(global_basis.inverse() * (linear_velocity - _stream)).z
	var blade := 0.32 if kind == "karve" else 0.16
	apply_torque(Vector3.UP * -rudder * 0.5 * WATER * blade * ahead * absf(ahead) * k.length * 0.5 * 1.6)
	# One paddler holds about 90 newtons.
	apply_central_force(-global_basis.z * paddle * 90.0)
	apply_torque(Vector3.UP * -rudder * 70.0 * (0.35 + absf(paddle)))


func _sail(_delta: float) -> void:
	var k: Dictionary = KINDS[kind]
	if k.sail <= 0.0:
		return
	var air := apparent_wind()
	var speed := air.length() * Seaworthy.gust(sky.wind.length(), time)
	var bow := Vector2(-global_basis.z.x, -global_basis.z.z).normalized()
	var angle := wind_angle()
	var side := signf(bow.angle_to(-air))
	# The yard is braced so that the sail halves the angle between the wind and the stern.
	var brace: float = clampf((180.0 - angle) * 0.5, 0.0, 62.0)
	_sail_node.rotation.y = deg_to_rad(brace) * side
	var close: float = k.close - (Fitting.CLOSER if fits.has("storm_sail") else 0.0)
	var drawing: float = smoothstep(close - 12.0, close + 14.0, angle)
	cloth.set_shader_parameter("furled", 1.0 - sail)
	cloth.set_shader_parameter("torn", tear)
	cloth.set_shader_parameter("fill", drawing * clampf(speed / 9.0, 0.0, 1.0))
	if sail <= 0.0 or speed < 0.1:
		return
	var press: float = 0.5 * AIR * k.sail * sail * speed * speed * (1.0 - 0.9 * tear)
	# Drive and side coefficients of a square sail by the angle of the apparent wind.
	var drive := drawing * lerpf(0.55, 1.25, smoothstep(60.0, 130.0, angle))
	var across := drawing * 1.05 * sin(deg_to_rad(angle)) * (1.0 - 0.45 * smoothstep(90.0, 160.0, angle))
	if drawing < 0.05:
		drive = -0.12
	var left := Vector2(bow.y, -bow.x)
	var leeward := left * signf(left.dot(air))
	var force := bow * press * drive + leeward * press * across
	var height: float = k.mast * 0.55
	apply_force(Vector3(force.x, 0, force.y), global_basis * Vector3(0, height * 0.55, 0))
