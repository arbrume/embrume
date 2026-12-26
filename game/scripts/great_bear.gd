## The great bear as an opponent: it sleeps in its arena, wakes to whoever comes close, and fights in
## three phases. `advance` decides, `_draw` shows; the moves themselves are those of `Bear`.
##
## `GreatBear.new()`, `add_child`, then `setup(landscape, player, middle, radius, pillars)`; `written` and
## `restore` are for the saved game.
class_name GreatBear
extends Node3D

## It woke, weakened into the next phase, went back to sleep, or died.
signal changed(mood: String, phase: int)
signal died

const HEALTH := 900.0
## Shares of its health at which the second and the third phase begin.
const PHASES := [0.66, 0.33]
## Closer than this it wakes, in meters.
const WAKES := 9.0
## Harm of each blow, of 100, and how far it reaches from the middle of the bear, in meters.
const SWIPE := 28.0
const CHARGE := 45.0
const SLAM := 42.0
const QUAKE := 16.0
const SWIPE_REACH := 3.5
const CHARGE_REACH := 2.1
const SLAM_REACH := 4.0
const QUAKE_REACH := 9.0
## What it hurts itself on a pillar, and how much more a blow does while it staggers.
const PILLAR := 30.0
const OPEN := 1.5
## Half its width among the pillars.
const GIRTH := 1.0
## Seconds that somebody has to be gone before it gives up, and health per second that comes back in its sleep.
const GIVES_UP := 4.0
const HEALS := 45.0
## Attacks between two rests, seconds of a rest, seconds between two attacks: per phase.
const SPREE := [2, 3, 4]
const REST := [3.8, 3.2, 2.8]
const PAUSE := [1.0, 0.7, 0.45]
const PACE := [2.2, 2.7, 3.2]
const RUN := [8.5, 9.5, 10.5]
const LOOT := {"bear_hide": 6, "fat": 8, "great_claw": 1}

var landscape: Landscape
var player: Player
var middle := Vector3.ZERO
var radius := 12.0
## What it cannot pass: x and z the place of each, y its radius.
var pillars: Array[Vector3] = []
## Where the floor is: anything with `height(x, z)`. What the landscape has at the middle, unless set before `setup`.
var ground: Object = null

var at := Vector3.ZERO
var yaw := 0.0
var speed := 0.0
## asleep, wakes, fights, charges, staggers, rests, returns or dead.
var mood := "asleep"
var health := HEALTH
var dead: bool:
	get:
		return mood == "dead"
## Whether it has risen against somebody.
var awake: bool:
	get:
		return mood in ["wakes", "fights", "charges", "staggers", "rests"]
var phase := 0
var bear: Bear
var random := RandomNumberGenerator.new()

var _home_yaw := 0.0
var _wait := 0.0
var _left := 0
var _landed := false
var _run := 0.0
var _met := false
var _last := ""
var _roars := false
var _shaking := 0.0
var _late := 0.0
var _taken := false
var _gone := 0.0
var _voice := AudioStreamPlayer3D.new()


## `center` is on the floor, `wide` the radius of the free ground in meters, `stones` as `pillars`.
func setup(land: Landscape, who: Player, center: Vector3, wide: float, stones: Array) -> void:
	landscape = land
	player = who
	middle = center
	radius = wide
	pillars.assign(stones)
	if ground == null:
		ground = land.land_at(center) if land.has_method("land_at") else land.world
	at = center
	at.y = ground.height(at.x, at.z)
	add_to_group(Bears.OFFERS)
	bear = Bear.new()
	add_child(bear)
	bear.setup("great_bear", ground)
	bear.answer = struck
	bear.add_to_group(Blows.GROUP)
	_voice.unit_size = 16.0
	_voice.max_distance = 220.0
	_voice.position = Vector3(0, 0.8, -0.9)
	bear.add_child(_voice)
	bear.mover.settle(at, yaw)
	bear.pose(0.001, at, yaw, "rest")


## Share of its health.
func share() -> float:
	return health / HEALTH


func _process(delta: float) -> void:
	if bear == null:
		return
	delta = minf(delta, 0.1)
	advance(delta)
	_draw(delta)


## What is saved of it.
func written() -> Dictionary:
	return {dead = dead, taken = _taken}


## Takes up what was saved, after `setup`: one that died lies there still, unless it was skinned.
func restore(state: Dictionary) -> void:
	if not state.get("dead", false) or bear == null:
		return
	mood = "dead"
	health = 0.0
	_taken = state.get("taken", false)
	bear.remove_from_group(Blows.GROUP)
	bear.mover.topple(1.0)
	bear.mover.fallen = 1.0
	if _taken:
		bear.queue_free()
		bear = null


## What it does next, without drawing.
func advance(delta: float) -> void:
	if bear == null or mood == "dead":
		return
	_wait -= delta
	var to := (player.position - at) * Vector3(1, 0, 1)
	var away := to.length()
	_gone = 0.0 if _here() else _gone + delta
	var here := _gone < GIVES_UP
	match mood:
		"asleep":
			health = minf(health + HEALS * delta, HEALTH)
			if _here() and away < WAKES:
				_wake()
		"wakes":
			_turn(to, 1.5, delta)
			if not bear.busy():
				_begin_spree()
		"returns":
			_go(middle, 2.4, delta)
			if _here() and away < WAKES * 1.5:
				phase = _phase()
				_wake()
			elif Vector2(at.x - middle.x, at.z - middle.z).length() < 0.8:
				mood = "asleep"
				phase = 0
				changed.emit(mood, phase)
		"fights":
			if not here:
				_leave()
			else:
				_fight(to, away, delta)
		"charges":
			_rush(to, away, delta)
		"staggers", "rests":
			speed = move_toward(speed, 0.0, 18.0 * delta)
			if not bear.busy() and _wait < 0.0:
				_begin_spree()
				if not here:
					_leave()
	if mood != "asleep":
		_crowd()


## Whether the castaway is in the arena, or close to its edge.
func _here() -> bool:
	return Vector2(player.position.x - middle.x, player.position.z - middle.z).length() < radius + 3.0 and absf(player.position.y - at.y) < 5.0 and not player.swimming


func _phase() -> int:
	return int(share() < PHASES[0]) + int(share() < PHASES[1])


func _wake() -> void:
	mood = "wakes"
	bear.perform("roar")
	_say("roar")
	changed.emit(mood, phase)


func _leave() -> void:
	mood = "returns"
	bear.release()
	changed.emit(mood, phase)


func _begin_spree() -> void:
	mood = "fights"
	_left = SPREE[phase] + random.randi_range(0, 1)
	_wait = 0.3


func _say(which: String, pitch := 0.62) -> void:
	_voice.stream = load("res://sounds/bear_%s.wav" % which)
	_voice.pitch_scale = pitch * random.randf_range(0.96, 1.04)
	_voice.play()


func _fight(to: Vector3, away: float, delta: float) -> void:
	match bear.act:
		"swipe":
			# It follows with the paw, and no more once the paw comes down.
			speed = move_toward(speed, 0.0, 8.0 * delta)
			if bear.moment < Bear.ACTS.swipe.hits[0] - 0.12:
				_turn(to, 2.6, delta)
			if bear.hits() and not _landed and away < SWIPE_REACH and _faces(to, 0.45):
				_landed = true
				player.hurt(SWIPE, at, "a great bear")
			return
		"slam":
			speed = move_toward(speed, 0.0, 8.0 * delta)
			if bear.moment < 1.2:
				_turn(to, 1.6, delta)
			if bear.hits() and not _landed:
				_landed = true
				_slam(away)
			return
		"ready":
			speed = 0.0
			_turn(to, 2.4, delta)
			if bear.moment > Bear.ACTS.ready.time - 0.12:
				_set_off(to, away)
			return
		"roar":
			speed = 0.0
			_turn(to, 1.5, delta)
			return
	_turn(to, 2.4, delta)
	if _roars:
		_roars = false
		bear.perform("roar")
		_say("roar", 0.56)
		return
	if _wait > 0.0:
		speed = move_toward(speed, 0.0, 6.0 * delta)
		return
	if _left <= 0:
		mood = "rests"
		_wait = REST[phase]
		bear.perform("huff")
		_say("huff")
		return
	if away > 7.0 and (_last != "ready" or phase == 2):
		_try("ready")
	elif away < SWIPE_REACH - 0.4 and _faces(to, 0.75):
		_try("slam" if phase > 0 and _last != "slam" and random.randf() < 0.4 else "swipe")
	elif away < SLAM_REACH + 1.5 and phase == 2 and _last != "slam" and random.randf() < delta:
		_try("slam")
	else:
		_go(player.position, PACE[phase], delta)


func _try(act: String) -> void:
	_last = act
	_left -= 1
	_landed = false
	_wait = PAUSE[phase]
	bear.perform(act)
	_say("growl" if act != "slam" else "roar")


func _set_off(to: Vector3, away: float) -> void:
	bear.act = ""
	mood = "charges"
	_met = false
	# It runs past the place where the castaway stood.
	_run = away + 6.0
	yaw = atan2(-to.x, -to.z)


## A charge: hardly a turn, until it meets a pillar, the edge, or has run past.
func _rush(to: Vector3, away: float, delta: float) -> void:
	var ahead := _ahead()
	if to.dot(ahead) > 3.0:
		_turn(to, 0.45, delta)
	speed = move_toward(speed, RUN[phase], 16.0 * delta)
	var from := at
	at += ahead * speed * delta
	_run -= speed * delta
	if not _met and away < CHARGE_REACH and to.dot(ahead) > -0.5:
		_met = true
		player.hurt(CHARGE, at, "a great bear")
	for p in pillars:
		var off: Vector3 = (at - p) * Vector3(1, 0, 1)
		if off.length() < p.y + GIRTH:
			at = from
			_hit_pillar(p)
			return
	if _run < 0.0 or not _inside(at + ahead * 1.5):
		mood = "fights"
		_wait = PAUSE[phase] + 0.7
	_settle()


func _hit_pillar(p: Vector3) -> void:
	mood = "staggers"
	speed = 0.0
	_wait = Bear.ACTS.stagger.time * Bear.ALL.great_bear.slow
	bear.perform("stagger")
	_say("growl", 0.7)
	landscape.sounds.crash(-2.0)
	_shaking = 0.35
	_dust((at + Vector3(p.x, at.y, p.z)) * 0.5 + Vector3(0, 0.8, 0), 1.0)
	_wound(PILLAR)


## Both paws come down: the blow close by, and the ground that shakes whoever stands on it.
func _slam(away: float) -> void:
	landscape.sounds.crash(0.0)
	_shaking = 0.8
	_dust(at + _ahead() * 1.8, 2.2)
	if away < SLAM_REACH:
		player.hurt(SLAM, at, "a great bear")
	elif away < QUAKE_REACH and player.on_ground():
		player.hurt(QUAKE * (1.0 - 0.5 * (away - SLAM_REACH) / (QUAKE_REACH - SLAM_REACH)), at, "a great bear")


func struck(amount: float, _from: Vector3) -> void:
	if mood == "dead":
		return
	_wound(amount * (OPEN if mood in ["staggers", "asleep"] else 1.0))
	if mood in ["asleep", "returns"]:
		_wake()


func _wound(amount: float) -> void:
	health -= amount
	if health <= 0.0:
		_die()
		return
	var now := _phase()
	if now > phase:
		phase = now
		_roars = true
		changed.emit(mood, phase)


func _die() -> void:
	health = 0.0
	mood = "dead"
	bear.act = ""
	bear.remove_from_group(Blows.GROUP)
	bear.mover.topple(1.0)
	_say("growl", 0.5)
	changed.emit(mood, phase)
	died.emit()


func _ahead() -> Vector3:
	return Vector3(-sin(yaw), 0, -cos(yaw))


func _faces(to: Vector3, share_of: float) -> bool:
	return to.normalized().dot(_ahead()) > share_of


func _turn(to: Vector3, quick: float, delta: float) -> void:
	if to.length() > 0.3:
		yaw = rotate_toward(yaw, atan2(-to.x, -to.z), quick * delta)


func _inside(p: Vector3) -> bool:
	return Vector2(p.x - middle.x, p.z - middle.z).length() < radius


## Walks to a place, round the pillars.
func _go(goal: Vector3, pace: float, delta: float) -> void:
	var way := ((goal - at) * Vector3(1, 0, 1)).normalized()
	for p in pillars:
		var off: Vector3 = (p - at) * Vector3(1, 0, 1)
		var room: float = p.y + GIRTH + 1.2
		if off.length() < room + 1.0 and off.dot(way) > 0.0:
			var side := Vector3(-off.z, 0, off.x).normalized()
			way = (way + side * (1.0 if side.dot(way) >= 0.0 else -1.0) * 1.6).normalized()
	_turn(way, 2.4, delta)
	speed = move_toward(speed, pace * maxf(_ahead().dot(way), 0.0), 6.0 * delta)
	at += _ahead() * speed * delta
	_settle()


## Keeps it in the arena, out of the pillars and on the floor.
func _settle() -> void:
	for p in pillars:
		var off: Vector3 = (at - p) * Vector3(1, 0, 1)
		var room: float = p.y + GIRTH
		if off.length() < room:
			at = Vector3(p.x, at.y, p.z) + (off.normalized() if off.length() > 0.01 else Vector3.RIGHT) * room
	var out := (at - middle) * Vector3(1, 0, 1)
	if out.length() > radius:
		at = Vector3(middle.x, at.y, middle.z) + out.normalized() * radius
	at.y = ground.height(at.x, at.z)


## Nobody stands inside it.
func _crowd() -> void:
	for along: float in [-0.8, 0.0, 0.9]:
		var off := (player.position - at - _ahead() * along) * Vector3(1, 0, 1)
		if off.length() < 0.95 and off.length() > 0.01 and absf(player.position.y - at.y) < 2.0:
			player.position += off.normalized() * (0.95 - off.length())


func _draw(delta: float) -> void:
	if bear == null:
		return
	_late += delta
	var eye := get_viewport().get_camera_3d().global_position
	var far := eye.distance_to(at)
	bear.visible = far < 250.0
	if _shaking > 0.0:
		_shaking = maxf(_shaking - delta, 0.0)
		var strong := _shaking * clampf(1.0 - player.position.distance_to(at) / 22.0, 0.0, 1.0)
		player.fighting.tilt += Vector2(randf_range(-1, 1), randf_range(-1, 1)) * 0.035 * strong
	if far > 60.0 and _late < 0.1 or mood == "dead" and bear.mover.fallen >= 1.0 and _late < 1.0:
		return
	bear.mover.look = player.position + Vector3(0, 1.3, 0) if mood in ["wakes", "fights", "rests"] else null
	bear.comb(far)
	var shown: String = {asleep = "rest", dead = "dead", returns = "walk", rests = "alert", staggers = "walk"}.get(mood, "attack")
	bear.pose(_late, at, yaw, shown)
	_late = 0.0


func _dust(where: Vector3, wide: float) -> void:
	var puff := Furniture._particles(Color(0.42, 0.36, 0.28, 0.5), 0.5 * wide, 1.4, 40, false)
	puff.one_shot = true
	puff.explosiveness = 0.95
	puff.process_material.spread = 85.0
	puff.process_material.initial_velocity_max = 4.0 * wide
	puff.finished.connect(puff.queue_free)
	add_child(puff)
	puff.global_position = where
	puff.emitting = true


## What the action key does with it: its body holds hides, fat and a claw.
func offer(eye: Vector3, forward: Vector3) -> Dictionary:
	if bear == null:
		return {}
	var to := at + Vector3(0, 0.6, 0) - eye
	if mood == "dead" and to.length() < 5.0 and to.normalized().dot(forward) > 0.6:
		return {text = "Take the hides, the fat and a claw", act = func() -> void:
			for key: String in LOOT:
				player.gain(key, LOOT[key])
			player.body.act("gather")
			_taken = true
			bear.queue_free()
			bear = null}
	if mood != "dead" and to.length() < 60.0 and (bear.middle() - eye).normalized().dot(forward) > 0.98:
		return {text = "%s, %s" % [Bear.ALL.great_bear.name, Bear.ALL.great_bear.latin]}
	return {}
