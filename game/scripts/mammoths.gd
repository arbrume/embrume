## Herds of woolly mammoths on the cold plains. They feed and wander, and turn to whoever comes near. One
## who stays close, or strikes one, has the whole herd against them until they are gone.
class_name Mammoths
extends Hunters

const HARM := 48.0
## Meters at which they turn to somebody, and at which they lose patience.
const WARY := 24.0
const CLOSE := 9.0
## Seconds of patience, and of anger.
const PATIENCE := 4.0
const ANGER := 25.0

## What each herd shares: `middle` where it goes, `wait` until it goes on, `patience`, and `angry` seconds.
var herds := {}


func _init() -> void:
	kind = "mammoth"
	biomes = {"Tundra": 0.30, "Steppe": 0.25}
	count = [3, 6]
	health = 900.0
	shown = 420.0
	hidden = 520.0
	spread = 9.0
	wide = 1.0
	cry = "trumpet"
	pitch = 0.9


func cross(by: Vector3) -> void:
	super(by)
	var moved := {}
	for cell: Vector2i in herds:
		moved[cell + Vector2i(roundi(by.x / CELL), 0)] = herds[cell]
		herds[cell].middle += by
	herds = moved


func _think(delta: float) -> void:
	var here := {}
	for one in animals:
		if one.mood != "dead":
			here[one.cell] = minf(here.get(one.cell, INF), one.at.distance_to(player.position))
			if not herds.has(one.cell):
				herds[one.cell] = {middle = one.home, wait = randf_range(30.0, 90.0), patience = PATIENCE, angry = 0.0}
	for cell: Vector2i in herds.keys():
		if not here.has(cell):
			herds.erase(cell)
			continue
		var herd: Dictionary = herds[cell]
		herd.wait -= delta
		herd.angry = maxf(herd.angry - delta, 0.0)
		herd.patience = clampf(herd.patience + delta * (-1.0 if here[cell] < CLOSE else 0.5), 0.0, PATIENCE)
		if herd.patience <= 0.0 and herd.angry <= 0.0:
			_anger(cell)
		if herd.wait < 0.0:
			herd.wait = randf_range(60.0, 150.0)
			var a := randf() * TAU
			var to: Vector3 = herd.middle + Vector3(cos(a), 0, sin(a)) * randf_range(25.0, 70.0)
			if bears.herds._walkable(to.x, to.z):
				herd.middle = to


func _anger(cell: Vector2i) -> void:
	if herds.has(cell):
		if herds[cell].angry <= 0.0:
			said.emit("The mammoths are angry.")
		herds[cell].angry = ANGER


func _live(one: Dictionary, delta: float) -> void:
	var herd: Dictionary = herds[one.cell]
	var away: float = one.at.distance_to(player.position)
	var was: String = one.mood
	if herd.angry > 0.0 and away < 60.0 and _reachable():
		one.mood = "charge"
	elif away < WARY:
		one.mood = "wary"
	else:
		one.mood = "roam"
	if one.mood != was and one.mood != "roam":
		one.node.release()
		one.node.act = ""
		if one.mood == "charge" or randf() < 0.4:
			one.node.perform("trumpet")
			_voice(one, "trumpet", 1.0 if one.mood == "charge" else 0.85)
	match one.mood:
		"roam":
			_wander(one, herd)
		"wary":
			one.want = 0.0
			_face(one, player.position, 1.0, delta)
		"charge":
			one.aim = player.position
			one.want = 6.5 if away > 3.6 and one.node.act != "gore" else 0.0
			_face(one, player.position, 1.4, delta)
			if away < 4.2 and not one.node.busy():
				one.landed = false
				one.node.perform("gore")
			_bites(one, HARM, 4.4)


## Each keeps its own place about the middle of the herd, and feeds there.
func _wander(one: Dictionary, herd: Dictionary) -> void:
	if not one.has("place"):
		one.place = one.home - herd.middle
	var goal: Vector3 = herd.middle + one.place
	var left := Vector2(goal.x - one.at.x, goal.z - one.at.z).length()
	if left > 5.0 and not one.node.busy():
		one.aim = goal
		one.want = 1.3
	elif left < 2.0 or one.want == 0.0:
		one.want = 0.0
		if one.node.act == "":
			one.node.perform("feed")
		if one.wait < 0.0:
			one.wait = randf_range(12.0, 40.0)
			one.place += Vector3(randf_range(-4, 4), 0, randf_range(-4, 4))
	if left > 5.0 and one.node.act == "feed":
		one.node.release()


func _hurt(one: Dictionary, _from: Vector3) -> void:
	_anger(one.cell)


func _lost(one: Dictionary) -> void:
	_anger(one.cell)


func _bearing(one: Dictionary) -> String:
	return {wary = "alert", charge = "attack"}.get(one.mood, "walk")
