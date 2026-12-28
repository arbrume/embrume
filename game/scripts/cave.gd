## The cave in the hill of the light: its drawing, its darkness and echo, the den in its hall, and the
## chamber behind, where a stone table tells of the next island. The rock itself is `EmbrumeCave`.
class_name Cave
extends Node3D

signal said(text: String)

const BUS := "Place"
## Share of daylight under which one stands in the dark, chosen by eye.
const DARK := 0.02
## Meters that the slab before the chamber is wide, high and thick, and seconds it takes to sink.
const SLAB := Vector3(3.4, 3.3, 0.55)
const SINKS := 7.0
const TABLE := Vector2(2.3, 1.15)
## Seconds between two drops, at least and at most.
const DRIPS := [0.7, 4.5]

var rock := EmbrumeCave.new()
## Whether this world has a cave.
var there := false
## `mouth`, `inward`, `hall`, `arena`, `pillars`, `chamber`, `door` and `passage`: see `EmbrumeCave.places`.
var places := {}
## Whether the way to the chamber is open, and the island that the table tells of, once it was read.
var opened := false
var clue: Variant = null
## The great bear of the hall.
var guard: GreatBear

var _player: Player
var _world: EmbrumeWorld
var _landscape: Landscape
var _next := Vector3.ZERO
var _slab := MeshInstance3D.new()
var _sunk := 0.0
var _table: Node3D
var _gloom := 0.0
var _look := 0
var _seen := true
var _reverb := AudioEffectReverb.new()
var _drops: Array[AudioStreamWAV] = []
var _drips: Array[AudioStreamPlayer3D] = []
var _wait := 1.0
var _kept: Array[Texture] = []


## Digs the cave below `top`; the clue leads to the special place of the northern woods.
func setup(land: Landscape, top: Vector3, beach: Vector3) -> void:
	_landscape = land
	_world = land.world
	there = rock.carve(_world, top)
	if not there:
		push_warning("no slope with room for a cave about %s" % top)
		return
	land.forest.refresh()
	places = rock.places()
	_next = _northern(beach)
	_tell_shaders()
	var walls := MeshInstance3D.new()
	walls.mesh = rock.mesh()
	walls.material_override = land.rock_material()
	add_child(walls)
	_frame_mouth()
	_furnish()
	_scratch()
	_shut_chamber()
	_lay_table()
	_make_sounds()


## The special place of the northern woods, or the next island in a world without one.
func _northern(beach: Vector3) -> Vector3:
	for site: Dictionary in _world.sites():
		if site.id == "boreal":
			return site.place
	return EmbrumeCave.next_island(_world, beach)


func _tell_shaders() -> void:
	var light := ImageTexture3D.new()
	var slices := rock.light_images()
	light.create(Image.FORMAT_RF, slices[0].get_width(), slices[0].get_height(), slices.size(), false, slices)
	var hole := ImageTexture.create_from_image(rock.rim_image())
	_kept = [light, hole]
	var frame := rock.frame()
	RenderingServer.global_shader_parameter_set("cave_light", light)
	RenderingServer.global_shader_parameter_set("cave_hole", hole)
	RenderingServer.global_shader_parameter_set("cave_mouth", frame[0])
	RenderingServer.global_shader_parameter_set("cave_way", frame[1])


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set("cave_mouth", Vector4.ZERO)


## The place that the stone table marks.
func leads_to() -> Vector3:
	return _next


## Whether a place is in the cave, not on the hill over it.
func holds(at: Vector3) -> bool:
	return there and rock.holds(at)


## Whether a place is in the cave or about its mouth.
func near(at: Vector3) -> bool:
	return there and rock.near(at)


## Share of the light of the sky at a place.
func daylight(at: Vector3) -> float:
	return rock.daylight(at) if there else 1.0


## Share of the sounds of the open that comes to a place: they carry farther in than the light.
func openness(at: Vector3) -> float:
	return clampf(pow(daylight(at), 0.3), 0.0, 1.0) if holds(at) else 1.0


## Direction from the mouth into the hill.
func _inward() -> Vector3:
	return places.inward


func _aside() -> Vector3:
	return _inward().cross(Vector3.UP).normalized()


# What lies about.


func _frame_mouth() -> void:
	var kit := Kit.new()
	var stone := _landscape.boulder_material()
	var k := 0
	for b: Vector4 in rock.boulders():
		k += 1
		var flat := 0.85 + 0.5 * fposmod(k * 0.618, 1.0)
		var turn := Basis.from_euler(Vector3(0.3 * sin(k * 1.7), k * 2.4, 0.3 * cos(k * 2.9)))
		kit.add(Shapes.stone(b.w, k, 24), Transform3D(turn.scaled_local(Vector3(1.0, flat, 0.8)), Vector3(b.x, b.y, b.z)), [stone])
	var stones := MeshInstance3D.new()
	stones.mesh = kit.mesh()
	add_child(stones)


func _bone(kit: Kit, at: Transform3D, long: float, thick: float, pale: Material) -> void:
	kit.pole(at * Vector3(0, 0, -long * 0.5), at * Vector3(0, 0, long * 0.5), thick, pale, null, 0.85)
	for end: float in [-0.5, 0.5]:
		for side: float in [-0.7, 0.7]:
			kit.add(Shapes.stone(thick * 1.5, 3, 8), at * Transform3D(Basis(), Vector3(side * thick, 0, end * long)), [pale])


func _rib(kit: Kit, at: Transform3D, wide: float, pale: Material) -> void:
	for k in 5:
		var a := lerpf(0.1, 2.2, k / 5.0)
		var b := lerpf(0.1, 2.2, (k + 1) / 5.0)
		kit.pole(at * Vector3(cos(a) * wide, sin(a) * wide, 0), at * Vector3(cos(b) * wide, sin(b) * wide, 0), 0.011, pale, null, 0.95)


func _skull(kit: Kit, at: Transform3D, pale: Material, dark: Material) -> void:
	kit.add(Shapes.stone(0.10, 4, 14), at * Transform3D(Basis().scaled(Vector3(0.9, 1.1, 1.15)), Vector3(0, 0.08, 0)), [pale])
	kit.add(Shapes.stone(0.055, 6, 12), at * Transform3D(Basis().scaled(Vector3(0.9, 0.9, 2.3)), Vector3(0, 0.055, -0.16)), [pale])
	for side: float in [-1.0, 1.0]:
		kit.add(Shapes.stone(0.024, 2, 8), at * Transform3D(Basis(), Vector3(side * 0.066, 0.10, -0.075)), [dark])
		kit.pole(at * Vector3(side * 0.04, 0.14, 0.03), at * Vector3(side * 0.16, 0.32, 0.10), 0.013, dark, null, 0.7)


## A whole skeleton that lies on its side, as an animal of `size` times a red deer has it: x is up its back.
func _skeleton(kit: Kit, place: Transform3D, size: float, pale: Material, dark: Material) -> void:
	var at := place * Transform3D(Basis(Vector3.BACK, 1.45).scaled(Vector3.ONE * size), Vector3(0, 0.17 * size, 0))
	var joint := func(p: Vector3, r: float) -> void: kit.add(Shapes.stone(r * size, 5, 8), Transform3D(Basis(), at * p), [pale])
	var limb := func(points: Array, thick: float) -> void:
		for k in points.size() - 1:
			kit.pole(at * (points[k] as Vector3), at * (points[k + 1] as Vector3), thick * size * (1.0 - 0.18 * k), pale, null, 0.85)
			joint.call(points[k], thick * 1.6)
		joint.call(points[-1], thick * 1.4)
	# The back from the tail to the neck, which bends to the skull.
	var spine: Array[Vector3] = []
	for k in 27:
		var t := k / 26.0
		spine.append(Vector3(0, 0.05 * sin(t * 5.0) + 0.45 * maxf(t - 0.68, 0.0), lerpf(0.75, -0.95, t)))
	for k in spine.size():
		joint.call(spine[k], lerpf(0.016, 0.027, minf(k / 8.0, 1.0)))
		if k > 5 and k < 20:
			kit.pole(at * spine[k], at * (spine[k] + Vector3(0, 0.075, 0.02)), 0.008 * size, pale, null, 0.6)
	for k in range(9, 19):
		var deep := 0.36 - 0.012 * absf(k - 14.0)
		for side: float in [-1.0, 1.0]:
			var last := spine[k]
			for j in range(1, 7):
				var a := j / 6.0 * 2.75
				var next := spine[k] + Vector3(side * 0.15 * sin(a), -deep * 0.5 * (1.0 - cos(a)), 0.03 * j / 6.0)
				kit.pole(at * last, at * next, 0.0085 * size, pale, null, 0.95)
				last = next
	for side: float in [-1.0, 1.0]:
		var ahead := 0.12 * side
		kit.board(at * Vector3(side * 0.09, -0.02, -0.30), at * Vector3(side * 0.13, -0.24, -0.45), Vector2(0.10, 0.012) * size, at.basis.x.normalized(), pale)
		limb.call([Vector3(side * 0.13, -0.24, -0.45), Vector3(side * 0.13, -0.46, -0.30 + ahead), Vector3(side * 0.12, -0.74, -0.42 + ahead), Vector3(side * 0.12, -0.98, -0.34 + ahead)], 0.019)
		kit.pole(at * Vector3(side * 0.02, 0.02, 0.40), at * Vector3(side * 0.10, -0.08, 0.62), 0.030 * size, pale, null, 0.7)
		limb.call([Vector3(side * 0.09, -0.08, 0.55), Vector3(side * 0.12, -0.38, 0.38 - ahead), Vector3(side * 0.12, -0.66, 0.62 - ahead), Vector3(side * 0.12, -0.98, 0.50 - ahead)], 0.021)
	_skull(kit, at * Transform3D(Basis(Vector3.RIGHT, -0.5).scaled(Vector3.ONE * 1.05), spine[-1] + Vector3(0, -0.06, -0.09)), pale, dark)


## Bones, more and more of them towards the hall.
func _furnish() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 77
	var kit := Kit.new()
	var pale := Landscape.plain(Color(0.66, 0.60, 0.48), 0.75)
	var old := Landscape.plain(Color(0.47, 0.41, 0.31), 0.85)
	var dark := Landscape.plain(Color(0.14, 0.11, 0.09), 0.8)
	var spots: Array[Vector3] = []
	var passage: PackedVector3Array = places.passage
	for k: int in [2, 3, 3, 4, 4, 4, 5, 5, 5, 5]:
		spots.append(passage[k] + Vector3(random.randf_range(-1.0, 1.0), 0, random.randf_range(-1.0, 1.0)))
	# A heap by the wall, where it eats.
	var heap: Vector3 = places.hall + (_aside() * 0.86 + _inward() * 0.5) * (places.arena - 1.0)
	for k in 34:
		var a := k * 2.4
		spots.append(heap + Vector3(cos(a), 0, sin(a)) * sqrt(k) * 0.36)
	for k in spots.size():
		var at := spots[k]
		at.y = rock.height(at.x, at.z) + 0.025 + (0.05 if k > 10 and k < 24 else 0.0)
		var place := Transform3D(Basis.from_euler(Vector3(random.randf_range(-0.2, 0.2), random.randf() * TAU, random.randf_range(-0.2, 0.2))), at)
		var stuff := pale if random.randf() < 0.55 else old
		match k % 5:
			0, 1: _bone(kit, place, random.randf_range(0.22, 0.42), random.randf_range(0.012, 0.02), stuff)
			2, 3: _rib(kit, place, random.randf_range(0.16, 0.26), stuff)
			_:
				if k % 2 == 0:
					_skull(kit, place, stuff, dark)
				else:
					_bone(kit, place, 0.18, 0.016, stuff)
	# Whole ones: along the last bend, by the heap and across the hall.
	var wall: Vector3 = places.hall + _inward() * (places.arena - 2.2)
	for one: Array in [[passage[4] + _aside() * 0.9, 0.85], [heap - _aside() * 2.4, 1.15], [wall - _aside() * 3.0, 1.0], [places.hall - _aside() * (places.arena - 2.4), 1.3]]:
		var there: Vector3 = one[0]
		there.y = rock.height(there.x, there.z)
		var turn := Basis(Vector3.UP, random.randf() * TAU)
		# It lies along the slope of the floor.
		var fore := turn * Vector3(0, 0, -0.7)
		fore.y = rock.height(there.x + fore.x, there.z + fore.z) - there.y
		turn = Basis.looking_at(fore.normalized())
		_skeleton(kit, Transform3D(turn, there), one[1], pale if random.randf() < 0.6 else old, dark)
	var bones := MeshInstance3D.new()
	bones.mesh = kit.mesh()
	bones.visibility_range_end = 60.0
	add_child(bones)


## Furrows of four claws, as a picture with its relief.
func _claws() -> Array[ImageTexture]:
	var color := Image.create(256, 256, false, Image.FORMAT_RGBA8)
	var depth := PackedFloat32Array()
	depth.resize(256 * 256)
	for y in 256:
		for x in 256:
			var deep := 0.0
			for claw in 4:
				var t := y / 255.0
				var line := 44.0 + claw * 46.0 + 26.0 * t + 9.0 * sin(t * 3.0 + claw) + 2.5 * sin(t * 31.0 + claw * 5.0)
				var from := 0.05 + 0.05 * absf(sin(claw * 3.1))
				var share := smoothstep(from, from + 0.10, t) * smoothstep(0.97 - 0.09 * (claw % 3), 0.70, t)
				deep = maxf(deep, share * smoothstep(8.5, 2.0, absf(x - line)))
			depth[y * 256 + x] = deep
			color.set_pixel(x, y, Color(0.60, 0.57, 0.52).lerp(Color(0.17, 0.15, 0.13), smoothstep(0.55, 1.0, deep)) * Color(1, 1, 1, smoothstep(0.05, 0.35, deep)))
	var normal := Image.create(256, 256, false, Image.FORMAT_RGBA8)
	for y in range(1, 255):
		for x in range(1, 255):
			var k := y * 256 + x
			var n := Vector3((depth[k + 1] - depth[k - 1]) * 2.2, (depth[k + 256] - depth[k - 256]) * 2.2, 1.0).normalized()
			normal.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5, color.get_pixel(x, y).a))
	color.generate_mipmaps()
	normal.generate_mipmaps()
	return [ImageTexture.create_from_image(color), ImageTexture.create_from_image(normal)]


## Marks of claws on the walls of the passage, higher than a head.
func _scratch() -> void:
	var pictures := _claws()
	var passage: PackedVector3Array = places.passage
	for k: Array in [[1, 1.0, 1.2], [2, -1.0, 2.1], [3, 1.0, 2.2], [4, -1.0, 2.4], [4, 1.0, 1.7], [5, -1.0, 2.2]]:
		var from: Vector3 = passage[k[0]] + Vector3(0, k[2], 0)
		var along := passage[mini(k[0] + 1, 6)] - passage[k[0] - 1]
		var way: Vector3 = along.cross(Vector3.UP).normalized() * k[1]
		var at := rock.wall(from, way)
		if at == from:
			continue
		var out := rock.face(at)
		var mark := Decal.new()
		mark.size = Vector3(1.0, 0.9, 1.2)
		mark.texture_albedo = pictures[0]
		mark.texture_normal = pictures[1]
		mark.upper_fade = 0.05
		mark.lower_fade = 0.05
		mark.distance_fade_enabled = true
		mark.distance_fade_begin = 30.0
		add_child(mark)
		var side := Vector3.UP.cross(out).normalized().rotated(out, 0.25 * k[1])
		mark.global_transform = Transform3D(Basis(side, out, side.cross(out)), at)


# The chamber.


func _shut_chamber() -> void:
	var size := SLAB
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.append_from(Shapes.board(Vector3(size.x, size.z, size.y)), 0, Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3.ZERO))
	_slab.mesh = tool.commit()
	_slab.material_override = _landscape.rock_material()
	add_child(_slab)
	_place_slab()


func _place_slab() -> void:
	# It stands in the neck, and sinks into the floor until its top is level with it.
	var foot: Vector3 = places.door + Vector3(0, SLAB.y * 0.5 - 0.35 - _sunk * (SLAB.y - 0.3), 0)
	_slab.global_transform = Transform3D(Basis(_aside(), Vector3.UP, _aside().cross(Vector3.UP)), foot)


## Lets the slab before the chamber sink.
func open() -> void:
	if not there or opened:
		return
	opened = true
	_landscape.sounds.rumble(4.0)
	said.emit("Behind the hall, stone grinds on stone.")


func _lay_table() -> void:
	_table = Node3D.new()
	add_child(_table)
	# One comes in at its long side, and reads it with the north up.
	_table.global_transform = Transform3D(Basis(_aside(), Vector3.UP, -_inward()), places.chamber + _inward() * 0.6)
	var stone := _landscape.rock_material()
	var kit := Kit.new()
	for side: float in [-0.72, 0.72]:
		kit.add(Shapes.stone(0.5, 12 + int(side * 4.0), 16), Transform3D(Basis().scaled(Vector3(0.55, 1.25, 0.8)), Vector3(side, 0.32, 0)), [stone])
	kit.add(Shapes.board(Vector3(TABLE.x + 0.34, 0.20, TABLE.y + 0.34)), Transform3D(Basis(), Vector3(0, 0.80, 0)), [stone])
	var body := MeshInstance3D.new()
	body.mesh = kit.mesh()
	_table.add_child(body)
	var map := MeshInstance3D.new()
	map.mesh = EmbrumeCave.relief(_world, TABLE.x, 0.05)
	map.material_override = Landscape.painted(0.8)
	map.position.y = 0.925
	_table.add_child(map)
	# One place is inlaid with red ochre.
	var red := Landscape.plain(Color(0.78, 0.13, 0.05), 0.45)
	var marks := Kit.new()
	var share := Vector2(EmbrumeWorld.wrap(_next.x), _next.z) / EmbrumeWorld.size()
	var at := Vector3(share.x * TABLE.x, 0.985, share.y * TABLE.x * 0.5)
	for k in 16:
		var a := k * TAU / 16
		var b := a + TAU / 16
		marks.pole(at + Vector3(cos(a), 0, sin(a)) * 0.10, at + Vector3(cos(b), 0, sin(b)) * 0.10, 0.009, red, null, 1.0)
	marks.stone(at + Vector3(0, 0.02, 0), 0.022, 5, red)
	var mark := MeshInstance3D.new()
	mark.mesh = marks.mesh()
	_table.add_child(mark)


## What the action key does at the table.
func offer(player: Player) -> Dictionary:
	if not there or not opened or player.position.distance_to(_table.global_position) > 2.6:
		return {}
	var to := _table.global_position + Vector3(0, 0.9, 0) - player.sight()
	if to.normalized().dot(player.ahead()) < 0.75:
		return {}
	return {text = "Read the stone table" if clue == null else "The stone table — its island is on your map", act = read_table}


## Copies the marked place to the map of the player.
func read_table() -> void:
	if clue == null:
		clue = _next
		_landscape.sounds.pick()
	said.emit("The whole world, cut in stone, and one island inlaid in red. Your map shows it with a “?”.")


# What is heard.


func _make_sounds() -> void:
	for pitch: float in [1100.0, 1500.0, 2100.0, 2700.0]:
		_drops.append(_drop(pitch))
	for k in 3:
		var voice := AudioStreamPlayer3D.new()
		voice.bus = BUS
		voice.unit_size = 5.0
		voice.max_distance = 45.0
		add_child(voice)
		_drips.append(voice)
	var bus := AudioServer.get_bus_index(BUS)
	for k in AudioServer.get_bus_effect_count(bus):
		if AudioServer.get_bus_effect(bus, k) is AudioEffectReverb:
			_reverb = AudioServer.get_bus_effect(bus, k)
			return
	_reverb.room_size = 0.86
	_reverb.damping = 0.35
	_reverb.predelay_msec = 45.0
	_reverb.wet = 0.0
	AudioServer.add_bus_effect(bus, _reverb)


## A drop into a shallow pool: a click, then a bubble that rings higher as it closes.
static func _drop(pitch: float) -> AudioStreamWAV:
	const RATE := 32000
	var bytes := PackedByteArray()
	var count := int(RATE * 0.22)
	bytes.resize(count * 2)
	var turn := 0.0
	for n in count:
		var t := float(n) / RATE
		var click := 0.35 * exp(-t * 900.0) * sin(t * 26000.0)
		var late := maxf(t - 0.018, 0.0)
		turn += TAU * pitch * (1.0 + 5.0 * late) / RATE
		var ring := 0.75 * exp(-late * 38.0) * sin(turn) * float(t > 0.018) * minf(late * 700.0, 1.0)
		bytes.encode_s16(n * 2, int(clampf(click + ring, -1.0, 1.0) * 30000.0))
	var wave := AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate = RATE
	wave.data = bytes
	return wave


func _drip(delta: float, eye: Vector3) -> void:
	_wait -= delta
	if _wait > 0.0 or _gloom < 0.3:
		return
	_wait = randf_range(DRIPS[0], DRIPS[1])
	for voice in _drips:
		if not voice.playing:
			var at := eye + Vector3(randf_range(-9.0, 9.0), 0, randf_range(-9.0, 9.0))
			at.y = rock.height(at.x, at.z)
			voice.global_position = at if rock.clearance(at + Vector3(0, 1, 0)) > 0.0 else eye + Vector3(0, -1.5, 0)
			voice.stream = _drops.pick_random()
			voice.volume_db = randf_range(-20.0, -9.0)
			voice.pitch_scale = randf_range(0.85, 1.2)
			voice.play()
			return


## Follows the eye: how dark it is there, whether the open air shows, and what is heard.
func advance(delta: float, eye: Vector3, sky: Sky3D) -> void:
	if not there:
		return
	var inside := rock.holds(eye)
	_gloom = move_toward(_gloom, 1.0 - openness(eye), delta * 1.5)
	_reverb.wet = 0.34 * smoothstep(0.1, 0.8, _gloom)
	_drip(delta, eye)
	sky.enclosed = 1.0 - smoothstep(0.0, 0.25, daylight(eye)) if inside else 0.0
	_look += 1
	if not inside or _look % 3 == 0:
		var out := not inside or rock.sees_out(eye)
		if out != _seen:
			_seen = out
			_landscape.show_open(out)
			sky.sun.visible = out
	if opened and _sunk < 1.0:
		_sunk = minf(_sunk + delta / SINKS, 1.0)
		rock.shut = _sunk < 0.75
		_place_slab()


# The guard, and the saved game.


## Puts the great bear in the hall.
func populate(player: Player) -> void:
	if not there:
		return
	_player = player
	if guard:
		guard.free()
	guard = GreatBear.new()
	add_child(guard)
	guard.setup(_landscape, player, places.hall, places.arena, places.pillars)
	guard.died.connect(open)
	for voice in guard.find_children("*", "AudioStreamPlayer3D", true, false):
		voice.bus = BUS


## Whether the fight goes on, for the music.
func fighting() -> bool:
	return guard != null and guard.awake


func written() -> Dictionary:
	return {opened = opened, clue = null if clue == null else [clue.x, clue.y, clue.z], guard = guard.written() if guard else {}}


## Takes back what `written` gave.
func restore(saved: Dictionary) -> void:
	if not there:
		return
	opened = saved.get("opened", false)
	_sunk = float(opened)
	rock.shut = not opened
	_place_slab()
	var at: Variant = saved.get("clue")
	clue = null if at == null else Vector3(at[0], at[1], at[2])
	if guard and guard.dead:
		populate(_player)
	if guard:
		guard.restore(saved.get("guard", {}))
