## What the castaway carried, left where they fell: a cairn with a bundle on land, the bundle on two
## logs at sea. Every death leaves its own, until all of it is taken back.
class_name Fallen
extends Node3D

signal said(text: String)

## Seconds of play that the help for the way home lasts, once a bundle is taken back.
const HELP := 240.0
## Meters per second of play at which a bundle drifts ashore, and how far it looks for a shore.
const DRIFT := 0.35
const FAR := 3000.0

var landscape: Landscape
var building: Building
## Each has its `id`, `at`, `day`, `bag`, whether it is `afloat`, the shore it drifts to (`aim`), and its `node`.
var markers: Array[Dictionary] = []

var _next := 1
var _hours := INF
var _wait := 0.0


func setup(land: Landscape, houses: Building) -> void:
	landscape = land
	building = houses


## Leaves what a bag holds at the place of a death; nothing for an empty bag.
func leave(at: Vector3, bag: Dictionary, hours: float) -> Dictionary:
	if bag.is_empty():
		return {}
	var spot := _spot(at)
	return _put({id = _next, at = spot, day = int(hours / 24.0) + 1, bag = bag.duplicate(), afloat = _deep(spot)})


func _put(marker: Dictionary) -> Dictionary:
	_next = maxi(_next, marker.id + 1)
	marker.aim = _shore(marker.at) if marker.afloat else marker.at
	marker.node = MeshInstance3D.new()
	add_child(marker.node)
	_dress(marker)
	markers.append(marker)
	return marker


func _dress(marker: Dictionary) -> void:
	marker.node.mesh = look(marker.afloat, landscape)
	marker.node.global_transform = Transform3D(Basis(Vector3.UP, marker.id * 2.4), marker.at)


func _deep(at: Vector3) -> bool:
	return landscape.depth(at.x, at.z) > 0.8 and not building.under(at)


## Whether one can walk up to a place and stand there.
func _open(at: Vector3) -> bool:
	if landscape.world.trees_near(at.x, at.z, 0.9).size() > 0 or building.push_out(at).distance_to(at) > 0.02:
		return false
	return building.under(at) or landscape.world.normal(at.x, at.z).y > 0.78 and not landscape.forest.holds(at + Vector3(0, 0.3, 0), 0.3)


## The closest place to a death that one can get at.
func _spot(from: Vector3) -> Vector3:
	if landscape.cave.holds(from):
		return Vector3(from.x, landscape.ground_at(from), from.z)
	for k in 4000:
		var at := from + Vector3(cos(k * 2.4), 0, sin(k * 2.4)) * sqrt(k) * 0.6
		var ground := landscape.world.height(at.x, at.z)
		if ground < -0.8 and (k > 0 or not building.under(from)):
			return Vector3(at.x, 0, at.z)
		at.y = building.stand(Vector3(at.x, maxf(from.y, ground), at.z), ground)
		if _open(at):
			return at
	return from


## The closest shore, or the place itself when there is none about.
func _shore(from: Vector3) -> Vector3:
	var reach := 8.0
	while reach < FAR:
		for k in 32:
			var at := from + Vector3(cos(k * TAU / 32), 0, sin(k * TAU / 32)) * reach
			if landscape.world.height(at.x, at.z) > 0.3:
				return at
		reach += 8.0
	return from


## Lets those at sea ride the waves and drift, for as long as passed on the clock of the game.
func advance(hours: float, time: float, delta: float) -> void:
	var past := clampf(hours - _hours, 0.0, 48.0) * Sky3D.HOUR
	_hours = hours
	_wait -= delta
	var eye := get_viewport().get_camera_3d().global_position
	for m in markers:
		if m.afloat:
			_drift(m, past)
			m.node.global_position = Crossing.nearest(m.at, eye) + Vector3(0, landscape.sea_height(m.at.x, m.at.z, time), 0)
			m.node.rotation = Vector3(0.07 * sin(time * 1.1 + m.id), m.id * 2.4, 0.09 * sin(time * 0.8))
		elif _wait < 0.0:
			# A floor that was taken away lets it down.
			var ground := landscape.ground_at(m.at)
			m.at.y = building.stand(m.at, ground)
			m.node.global_position = Crossing.nearest(m.at, eye)
	if _wait < 0.0:
		_wait = 1.0


func _drift(m: Dictionary, seconds: float) -> void:
	var way: Vector3 = (Crossing.nearest(m.aim, m.at) - m.at) * Vector3(1, 0, 1)
	var left := minf(DRIFT * seconds, way.length() + 2.0)
	if way.length() < 0.01:
		return
	way = way.normalized()
	while left > 0.0:
		var step := minf(left, 1.0)
		left -= step
		var next: Vector3 = m.at + way * step
		var ground := landscape.world.height(next.x, next.z)
		if ground > 0.25:
			next.y = ground
			if _open(next):
				m.at = next
				m.afloat = false
				_dress(m)
			else:
				# Under a cliff it stays in the water, where a swimmer gets at it.
				m.aim = m.at
			return
		m.at = Crossing.true_place(Vector3(next.x, 0, next.z))


## What the action key does with a bundle one looks at.
func offer(player: Player, reach := 3.2) -> Dictionary:
	for m in markers:
		var to: Vector3 = m.node.global_position + Vector3(0, 0.35, 0) - player.sight()
		if to.length() < reach + (2.0 if m.afloat else 0.0) and to.normalized().dot(player.ahead()) > 0.8:
			return {text = "Take back all you carried on day %d" % m.day, act = take.bind(m, player)}
	return {}


func take(m: Dictionary, player: Player) -> void:
	for key: String in m.bag:
		player.gain(key, int(m.bag[key]))
	player.heart = HELP
	if player.boat == null:
		player.body.act("gather")
	landscape.sounds.pick()
	m.node.queue_free()
	markers.erase(m)
	said.emit("All of it is still there. For some minutes you feel neither cold nor fatigue as much.")


func written() -> Array:
	return markers.map(func(m: Dictionary) -> Dictionary:
		return {id = m.id, at = [m.at.x, m.at.y, m.at.z], day = m.day, bag = m.bag, afloat = m.afloat})


func restore(saved: Array) -> void:
	for m in markers:
		m.node.queue_free()
	markers.clear()
	_hours = INF
	for s: Dictionary in saved:
		var bag := {}
		for key: String in s.bag:
			if Items.ALL.has(key):
				bag[key] = int(s.bag[key])
		_put({id = int(s.id), at = Vector3(s.at[0], s.at[1], s.at[2]), day = int(s.day), bag = bag, afloat = s.afloat})


static func look(afloat: bool, land: Landscape) -> ArrayMesh:
	var kit := Kit.new()
	var cut := land.wood_material("cut")
	var bark := land.bark_material(Pieces.OAK)
	var grey := Landscape.plain(Color(0.42, 0.40, 0.38))
	var hide := Landscape.plain(Color(0.33, 0.21, 0.13), 0.8)
	var cord := Landscape.plain(Color(0.55, 0.45, 0.28))
	var red := Landscape.plain(Color(0.60, 0.17, 0.10))
	var top := 0.62
	if afloat:
		top = 0.16
		for x: float in [-0.3, 0.3]:
			kit.pole(Vector3(x, 0.0, -0.75), Vector3(x, 0.0, 0.75), 0.13, bark, cut)
		for z: float in [-0.4, 0.4]:
			kit.pole(Vector3(-0.5, 0.13, z), Vector3(0.5, 0.13, z), 0.04, bark, cut)
	else:
		# Courses of stones, each narrower than the one below.
		for j in 4:
			var count: int = [9, 7, 5, 3][j]
			for k in count:
				var a := (k + 0.5 * j) * TAU / count
				var r: float = [0.42, 0.31, 0.21, 0.10][j]
				kit.stone(Vector3(cos(a) * r, 0.06 + j * 0.15, sin(a) * r), 0.155 - 0.012 * j, j * 9 + k, grey)
	# The bundle, tied twice, and a stick with a strip of cloth to be seen from afar.
	kit.add(Shapes.stone(0.25, 8, 18), Transform3D(Basis().scaled(Vector3(1.35, 0.9, 0.95)), Vector3(0, top + 0.13, 0)), [hide])
	for x: float in [-0.13, 0.13]:
		for k in 12:
			var a := k * TAU / 12
			var b := a + TAU / 12
			kit.pole(Vector3(x, top + 0.13 + sin(a) * 0.165, cos(a) * 0.235), Vector3(x, top + 0.13 + sin(b) * 0.165, cos(b) * 0.235), 0.014, cord, null, 1.0)
	kit.pole(Vector3(0.05, 0.0, -0.27), Vector3(0.12, top + 1.35, -0.33), 0.022, bark, cut)
	for k in 5:
		var from := Vector3(0.12 + k * 0.10, top + 1.22 - 0.012 * k * k, -0.33 + 0.03 * sin(k * 1.6))
		var to := Vector3(0.12 + (k + 1.06) * 0.10, top + 1.22 - 0.012 * (k + 1) * (k + 1), -0.33 + 0.03 * sin((k + 1) * 1.6))
		kit.board(from, to, Vector2(0.17 - 0.012 * k, 0.006), Vector3.BACK, red)
	return kit.mesh()
