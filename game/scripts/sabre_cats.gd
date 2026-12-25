## Sabre-toothed cats of the dry plains. One stalks through the grass towards a back, lies still when
## looked at, leaps once, and withdraws whatever comes of it.
class_name SabreCats
extends Hunters

const HARM := 46.0
## From how far it smells or sees somebody, and from how far it leaps.
const NOTICES := 60.0
const LEAPS := 8.5
const LEAP_SPEED := 12.5
## Seconds that it stays away after a leap, or after it was seen.
const AWAY := 300.0


func _init() -> void:
	kind = "sabre_cat"
	biomes = {"Savanna": 0.55, "Steppe": 0.45, "TropicalDryForest": 0.15}
	health = 110.0


func add(at: Vector3, cell := Vector2i(1 << 20, 0)) -> Dictionary:
	var one := super(at, cell)
	one.merge({spared = 0.0, seen = 0.0, way = Vector3.ZERO})
	return one


func _live(one: Dictionary, delta: float) -> void:
	var to: Vector3 = (player.position - one.at) * Vector3(1, 0, 1)
	var away := to.length()
	var looked := _watched(one.at)
	one.spared -= delta
	match one.mood:
		"roam":
			_stroll(one, 45.0)
			if one.spared < 0.0 and away < NOTICES and _reachable() and _flames_near(player.position) > 9.0:
				one.mood = "stalk"
				one.seen = 0.0
				one.wait = 90.0
		"stalk":
			_stalk(one, to, away, looked, delta)
		"crouch":
			one.want = 0.0
			_face(one, player.position, 5.0, delta)
			if not one.node.busy():
				one.mood = "leap"
				one.landed = false
				one.way = to.normalized()
				one.node.perform("leap")
		"leap":
			# In the air it cannot turn.
			one.want = 0.0
			one.speed = 0.0
			one.yaw = atan2(-one.way.x, -one.way.z)
			if one.node.moment < 0.62 and (not one.landed or away > 1.2):
				_step(one, one.way * LEAP_SPEED * delta)
			_bites(one, HARM, 2.0)
			if not one.node.busy():
				_withdraw(one)
		"warns":
			one.want = 0.0
			_face(one, player.position, 4.0, delta)
			if not one.node.busy():
				if away < 4.0:
					_gather(one)
				else:
					_withdraw(one)
		"leave":
			one.want = 9.0 if away < 45.0 else 3.0
			if one.at.distance_to(one.aim) < 4.0 or one.wait < 0.0:
				if away < 60.0:
					_away(one, player.position, 60.0)
					one.wait = 8.0
				else:
					one.mood = "roam"
					one.home = one.at


## Creeps up while nobody looks; lies flat while somebody does.
func _stalk(one: Dictionary, to: Vector3, away: float, looked: float, delta: float) -> void:
	if not _reachable() or away > NOTICES * 1.6 or _flames_near(player.position) < 9.0 or one.wait < 0.0:
		_withdraw(one)
		one.spared = 60.0
		return
	var eyed := looked > 0.80 and away < 45.0
	# From close by it is seen, even in the grass.
	one.seen = maxf(one.seen + delta * (1.0 if eyed and away < 22.0 else -0.4), 0.0)
	if one.seen > 2.2:
		one.mood = "warns"
		one.node.perform("snarl")
		_voice(one, "bear_roar", 1.45)
		return
	if away < LEAPS and looked < 0.55:
		_gather(one)
		return
	if eyed:
		one.want = 0.0
		_face(one, player.position, 1.5, delta)
		return
	# Round to the back, then straight in.
	var behind := player.position - Vector3(-sin(player.yaw), 0, -cos(player.yaw)) * minf(away * 0.7, 18.0)
	one.aim = behind if looked > 0.0 and away > 12.0 else player.position
	one.want = 3.2 if away > 32.0 else 1.5
	if away < LEAPS * 0.75 and looked < 0.80:
		_gather(one)


## The warning before the leap: it gathers itself and growls.
func _gather(one: Dictionary) -> void:
	one.mood = "crouch"
	one.node.perform("crouch")
	_voice(one, "bear_growl", 1.35)


func _withdraw(one: Dictionary) -> void:
	one.mood = "leave"
	one.spared = AWAY
	one.wait = 10.0
	_away(one, player.position, 70.0)


func _hurt(one: Dictionary, from: Vector3) -> void:
	one.mood = "leave"
	one.spared = AWAY
	one.wait = 10.0
	_away(one, from, 70.0)


func noise(at: Vector3, reach: float) -> void:
	for one in animals:
		if one.mood not in ["dead", "leap", "leave"] and one.at.distance_to(at) < reach and reach > 50.0:
			_hurt(one, at)


func _bearing(one: Dictionary) -> String:
	return {stalk = "stalk", crouch = "attack", leap = "attack", warns = "attack", leave = "flee"}.get(one.mood, "rest" if one.speed < 0.1 and one.wait > 5.0 else "walk")
