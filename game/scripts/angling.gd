## Fishing with a rod: the cast, the wait, the bite and the fight.
class_name Angling
extends Node3D

signal said(text: String)
signal caught(kind: String)

## Longest cast, in meters.
const FAR := 15.0
## Time to strike once the float goes under, in seconds.
const STRIKE := 1.5

var player: Player
var shoals: Shoals
var landscape: Landscape
var sky: Sky3D
## "", "cast", "wait", "bite" or "fight".
var state := ""
## Fish landed in this game.
var landed := 0

var _float := MeshInstance3D.new()
var _line := MeshInstance3D.new()
var _from := Vector3.ZERO
var _at := Vector3.ZERO
var _stood := Vector3.ZERO
var _time := 0.0
var _until := 0.0
var _kind := ""
var _fish := {}
## Way left to the angler, and the pull on the line, which breaks at 1.
var _left := 0.0
var _pull := 0.0
var _random := RandomNumberGenerator.new()


func setup(who: Player, fish: Shoals, land: Landscape, air: Sky3D) -> void:
	player = who
	shoals = fish
	landscape = land
	sky = air
	var cork := Shapes.log_mesh(0.14, 0.036, 0.6)
	_float.mesh = Kit.new().add(cork, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0.02, 0)), [Landscape.plain(Color(0.80, 0.22, 0.10), 0.5)]).mesh()
	add_child(_float)
	var thread := CylinderMesh.new()
	thread.height = 1.0
	thread.top_radius = 0.005
	thread.bottom_radius = 0.005
	thread.radial_segments = 4
	_line.mesh = thread
	_line.material_override = Landscape.plain(Color(0.92, 0.90, 0.82))
	_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_line)
	reel_in()


func reel_in() -> void:
	if not _fish.is_empty():
		shoals.forget(_fish, false)
		_fish = {}
	state = ""
	if player.body:
		player.body.keep("")
	_float.visible = false
	_line.visible = false


## The water one looks at within a cast, or an empty place.
func _water_ahead() -> Vector3:
	var eye := player.sight()
	var way := player.ahead()
	for k in 60:
		var p := eye + way * (1.0 + k * (FAR - 1.0) / 59.0)
		if p.y < landscape.world.height(p.x, p.z):
			return Vector3.INF
		if p.y < 1.0 or k % 2 == 0:
			var here := shoals.water(p.x, p.z, player.time)
			if not here.is_empty() and p.y <= here.level + 0.02:
				return Vector3(p.x, here.level, p.z)
	return Vector3.INF


func offer() -> Dictionary:
	match state:
		"wait":
			return {text = "Wait for the float to go under"}
		"bite":
			return {text = "Strike!  (click)"}
		"fight":
			return {text = "%s   line %s   %.0f m" % ["Hold the button to reel in" if _pull < 0.65 else "Let go!", "▮".repeat(roundi(_pull * 10.0)) + "▯".repeat(10 - roundi(_pull * 10.0)), _left]}
	var at := _water_ahead()
	return {} if at == Vector3.INF else {text = "Cast the line  (click)"}


## The button is pressed with the rod in the hand.
func use() -> void:
	match state:
		"":
			_at = _water_ahead()
			if _at == Vector3.INF:
				said.emit("Look at water within %d m to cast." % FAR)
				return
			_stood = player.position
			_from = player.rod_tip()
			_time = 0.0
			state = "cast"
			player.body.act("cast")
		"wait", "cast":
			reel_in()
		"bite":
			state = "fight"
			# A fish runs with the line first, a heavy one farther.
			_left = maxf(player.position.distance_to(_at), 4.0) + 3.0 * sqrt(Items.ALL[_kind].mass)
			_pull = 0.35


func _process(delta: float) -> void:
	if state == "":
		return
	if player.held() != "rod" or player.position.distance_to(_stood) > 4.0:
		reel_in()
		return
	_time += delta
	match state:
		"cast":
			var t := minf(_time / 0.8, 1.0)
			_float.global_position = _from.lerp(_at, t) + Vector3.UP * sin(t * PI) * 1.6
			if t >= 1.0:
				_land_float()
		"wait":
			_drift()
			if not _fish.is_empty() and _time > _until and (_fish.at as Vector3).distance_to(_at) < 0.8 or _time > _until + 12.0:
				if _kind == "":
					_until = _time + 20.0
				else:
					state = "bite"
					_time = 0.0
					landscape.sounds.step("water", 1.0)
		"bite":
			_drift()
			_float.global_position.y -= 0.10 + 0.05 * sin(_time * 21.0)
			if _time > STRIKE:
				said.emit("It let go.")
				shoals.forget(_fish, false)
				_fish = {}
				_wait_again()
		"fight":
			_fight(delta)
	# The rod is held over the water, and pulled when a fish fights.
	if state != "cast":
		player.body.keep("reel" if state == "fight" else "angle" if state != "" else "")
	_draw_line()


func _land_float() -> void:
	landscape.sounds.step("water", 1.2)
	var here := shoals.water(_at.x, _at.z, player.time)
	_kind = Fish.pick(here.kinds, _random.randf()) if not here.is_empty() else ""
	_wait_again()


## Fish bite best at dawn and at dusk.
func _wait_again() -> void:
	state = "wait"
	_time = 0.0
	var clock := fposmod(sky.hours, 24.0)
	var eager := smoothstep(3.0, 0.0, minf(absf(clock - 6.0), absf(clock - 19.5)))
	_until = _random.randf_range(4.0, 14.0) * lerpf(1.0, 0.5, eager)
	if _kind != "":
		_fish = shoals.lure(_kind, _at, player.time)


func _drift() -> void:
	var here := shoals.water(_at.x, _at.z, player.time)
	if here.is_empty():
		reel_in()
		return
	_float.global_position = Vector3(_at.x, here.level, _at.z)


## Reeling brings the fish in and strains the line; a heavy one strains it more, and rests less.
func _fight(delta: float) -> void:
	var mass: float = Items.ALL[_kind].mass
	var strong := clampf(0.25 + 0.30 * sqrt(mass), 0.3, 1.0)
	var surge := maxf(sin(_time * 1.9 + mass) + 0.4 * sin(_time * 4.3), 0.0) * strong
	var reeling := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not player.busy
	if reeling:
		_left -= delta * lerpf(3.4, 1.5, strong) * (1.0 - 0.7 * surge)
		_pull += delta * (0.10 + 0.95 * surge)
	else:
		_left += delta * 1.3 * surge
		_pull -= delta * 0.75
	_pull = clampf(_pull, 0.0, 1.0)
	if _pull >= 1.0:
		said.emit("The line broke loose: it got away.")
		reel_in()
		return
	if _left > FAR + 12.0:
		said.emit("It swam off with the bait.")
		reel_in()
		return
	var way := _at - player.position
	way.y = 0.0
	var at := player.position + way.normalized() * minf(_left, way.length())
	var here := shoals.water(at.x, at.z, player.time)
	var y: float = here.level if not here.is_empty() else landscape.world.height(at.x, at.z)
	_float.global_position = Vector3(at.x + 0.3 * sin(_time * 2.3) * strong, y, at.z + 0.3 * cos(_time * 1.7) * strong)
	if not _fish.is_empty() and not here.is_empty():
		_fish.at = _float.global_position - Vector3(0, 0.2, 0)
		_fish.aim = _fish.at + way
	if _left < 1.4:
		_land()


func _land() -> void:
	landed += 1
	player.gain(_kind)
	said.emit("Caught: %s, %.1f kg" % [Items.ALL[_kind].name.to_lower(), Items.ALL[_kind].mass])
	shoals.forget(_fish, true)
	_fish = {}
	_show_catch(_kind, _float.global_position)
	landscape.sounds.pick()
	caught.emit(_kind)
	reel_in()


## The fish leaps out of the water to the angler, who holds it up for a moment.
func _show_catch(kind: String, from: Vector3) -> void:
	var prize := MeshInstance3D.new()
	prize.mesh = shoals.mesh(kind)
	add_child(prize)
	var ahead := Vector3(-sin(player.yaw), 0, -cos(player.yaw))
	var to := player.position + ahead * 0.55 + Vector3(0, 1.2, 0)
	var fly := func(t: float) -> void:
		prize.global_position = from.lerp(to, t) + Vector3.UP * sin(t * PI) * 0.9
		prize.global_basis = Basis.from_euler(Vector3(0.9 * (1.0 - t) + 0.12 * sin(t * 40.0), player.yaw + PI * 0.5, 0))
		prize.set_instance_shader_parameter("beat", fposmod(t * 5.0, 1.0))
		prize.set_instance_shader_parameter("effort", 1.2)
	var hold := func(t: float) -> void:
		prize.global_position = to + Vector3(0, 0.015 * sin(t * 30.0), 0)
		prize.global_basis = Basis.from_euler(Vector3(0.10 * sin(t * 26.0) * (1.0 - t), player.yaw + PI * 0.5, 0))
		prize.set_instance_shader_parameter("beat", fposmod(t * 7.0, 1.0))
	var tween := create_tween()
	tween.tween_method(fly, 0.0, 1.0, 0.7)
	tween.tween_method(hold, 0.0, 1.0, 1.8)
	tween.tween_callback(prize.queue_free)


func _draw_line() -> void:
	if state == "":
		return
	_float.visible = true
	_line.visible = true
	var a := player.rod_tip()
	var b := _float.global_position + Vector3(0, 0.05, 0)
	var way := b - a
	if way.length() < 0.01:
		return
	var side := way.normalized().cross(Vector3.RIGHT if absf(way.normalized().x) < 0.9 else Vector3.UP).normalized()
	_line.global_transform = Transform3D(Basis(side, way, side.cross(way.normalized())), (a + b) * 0.5)
