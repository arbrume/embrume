## Packs of wolves in the northern woods. By day they watch from afar and go. At night, or when somebody
## is weak, they circle, test, and bite whoever turns their back; fire and losses take their courage.
class_name Wolves
extends Hunters

const HARM := 12.0
## Rings about the player, in meters: where they watch, and where they circle.
const FAR_RING := 34.0
const RING := 13.0
## Seconds that a pack circles at most, and that it stays away after.
const PATIENCE := 100.0
const AWAY := 240.0

## Each cell's pack: `mood` (roam, watch, circle, leave), `bold` from 0 to 1, `wait`, `turn` of the ring,
## `next` seconds to the next test, `spared` seconds without interest.
var packs := {}


func _init() -> void:
	kind = "wolf"
	biomes = {"Boreal": 0.45, "Tundra": 0.12}
	count = [3, 5]
	health = 45.0


func cross(by: Vector3) -> void:
	super(by)
	var moved := {}
	for cell: Vector2i in packs:
		moved[cell + Vector2i(roundi(by.x / CELL), 0)] = packs[cell]
	packs = moved


func members(cell: Vector2i) -> Array[Dictionary]:
	return animals.filter(func(one: Dictionary) -> bool: return one.cell == cell and one.mood != "dead")


## Somebody hurt, worn out or bleeding is easy prey.
func _weak() -> bool:
	return player.health < 45.0 or player.fighting.wounds > 35.0 or player.stamina < 12.0


func _think(delta: float) -> void:
	for cell: Vector2i in packs.keys():
		if members(cell).is_empty():
			packs.erase(cell)
	for one in animals:
		if one.mood != "dead" and not packs.has(one.cell):
			packs[one.cell] = {mood = "roam", bold = 0.35, wait = randf_range(10.0, 40.0), turn = randf() * TAU, next = 4.0, spared = 0.0, full = 0}
	for cell: Vector2i in packs:
		_lead(packs[cell], members(cell), delta)


func _lead(pack: Dictionary, wolves: Array[Dictionary], delta: float) -> void:
	pack.full = maxi(pack.full, wolves.size())
	pack.wait -= delta
	pack.spared -= delta
	var near := INF
	for one in wolves:
		near = minf(near, one.at.distance_to(player.position))
	var night := sky.day_light() < 0.3
	match pack.mood:
		"roam":
			if night and pack.wait < 0.0:
				pack.wait = randf_range(50.0, 120.0)
				var one: Dictionary = wolves.pick_random()
				one.node.perform("howl")
				_voice(one, "wolf_howl", 1.0)
			if near < 65.0 and pack.spared < 0.0 and _reachable():
				pack.mood = "watch"
				pack.wait = randf_range(10.0, 18.0)
		"watch":
			if near > 110.0 or not _reachable():
				_leave(pack, wolves, 60.0)
			elif night or _weak():
				if pack.wait < 6.0:
					pack.mood = "circle"
					pack.wait = PATIENCE
					pack.bold = 0.35
					var one: Dictionary = wolves[0]
					one.node.perform("howl")
					_voice(one, "wolf_howl", 1.05)
					said.emit("Wolves.")
			elif pack.wait < 0.0 or near < 15.0:
				_leave(pack, wolves, AWAY)
		"circle":
			var warm := _flames_near(player.position) < 7.0
			pack.bold = clampf(pack.bold + delta * (-0.07 if warm else 0.035 if _weak() else 0.018), -0.1, 1.0)
			pack.turn += delta * 0.22
			pack.next -= delta
			if pack.bold < 0.0 or pack.wait < 0.0 or near > 90.0 or not _reachable() or not night and not _weak():
				_leave(pack, wolves, AWAY)
			elif pack.next < 0.0 and not warm:
				pack.next = randf_range(3.0, 6.0) * lerpf(1.3, 0.6, pack.bold)
				_send(pack, wolves)
		"leave":
			if pack.wait < 0.0:
				pack.mood = "roam"
				pack.wait = 20.0
				for one in wolves:
					one.mood = "roam"


## The one most behind the player's back goes in; two at a time once they are bold.
func _send(pack: Dictionary, wolves: Array[Dictionary]) -> void:
	var busy := wolves.filter(func(one: Dictionary) -> bool: return one.mood == "test").size()
	if busy >= (2 if pack.bold > 0.7 else 1):
		return
	var ready := wolves.filter(func(one: Dictionary) -> bool: return one.mood == "circle")
	if ready.is_empty():
		return
	ready.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _watched(a.at) < _watched(b.at))
	ready[0].mood = "test"
	ready[0].wait = 7.0
	_voice(ready[0], "bear_growl", 1.6)


func _leave(pack: Dictionary, wolves: Array[Dictionary], spared: float) -> void:
	pack.mood = "leave"
	pack.wait = 14.0
	pack.spared = spared
	for one in wolves:
		one.mood = "leave"
		_away(one, player.position, 100.0)


func _live(one: Dictionary, _delta: float) -> void:
	var pack: Dictionary = packs[one.cell]
	var away: float = one.at.distance_to(player.position)
	if one.mood == "roam" and pack.mood in ["watch", "circle"] or one.mood == "watch" and pack.mood == "circle":
		one.mood = pack.mood
	match one.mood:
		"roam":
			_stroll(one, 30.0)
		"watch", "circle":
			_ring(one, pack, away)
		"test":
			_test(one, pack, away)
		"back":
			one.want = 6.0
			if one.wait < 0.0 or away > RING - 1.0:
				one.mood = pack.mood if pack.mood in ["circle", "watch"] else "leave"
		"leave":
			one.want = 7.0 if away < 70.0 else 2.2
			if one.at.distance_to(one.aim) < 4.0 and away < 80.0:
				_away(one, player.position, 60.0)
			if pack.mood == "roam":
				one.mood = "roam"
				one.home = one.at


## Its place in the ring that turns about the player.
func _ring(one: Dictionary, pack: Dictionary, away: float) -> void:
	var wolves := members(one.cell)
	var ring := FAR_RING if one.mood == "watch" else lerpf(RING + 4.0, RING - 3.0, clampf(pack.bold, 0.0, 1.0))
	if one.mood == "circle" and _flames_near(player.position) < 7.0:
		ring = RING + 5.0
	var a: float = pack.turn + wolves.find(one) * TAU / wolves.size()
	var aim := player.position + Vector3(cos(a), 0, sin(a)) * ring
	if bears.herds._walkable(aim.x, aim.z):
		one.aim = aim
	var left: float = one.at.distance_to(one.aim)
	one.want = 0.0 if one.mood == "watch" and left < 6.0 else 6.5 if left > 14.0 or away < ring * 0.6 else 2.8


## Runs in. Before somebody who faces it, it snarls and turns back; it bites a back, or when bold.
func _test(one: Dictionary, pack: Dictionary, away: float) -> void:
	one.aim = player.position
	one.want = 7.0 if away > 2.0 else 0.0
	if _bites(one, HARM, 1.9):
		pack.bold = minf(pack.bold + 0.12, 1.0)
	if one.node.act == "bite":
		if one.node.moment > 0.55:
			_back(one)
		return
	var faced := _watched(one.at) > 0.45
	if away < 3.8 and faced and pack.bold < 0.75 and not _weak():
		one.node.perform("snarl")
		_back(one)
	elif away < 1.7:
		one.landed = false
		one.node.perform("bite")
		_voice(one, "bear_growl", 1.9)
	elif one.wait < 0.0:
		_back(one)


func _back(one: Dictionary) -> void:
	one.mood = "back"
	one.wait = randf_range(1.6, 2.6)
	_away(one, player.position, RING)


func _hurt(one: Dictionary, from: Vector3) -> void:
	var pack: Dictionary = packs.get(one.cell, {})
	one.mood = "back"
	one.wait = 5.0
	_away(one, from, 25.0)
	if not pack.is_empty():
		pack.bold -= 0.25
		if pack.mood in ["roam", "watch"]:
			_leave(pack, members(one.cell), AWAY)


## A pack that has lost a third of its wolves gives up.
func _lost(one: Dictionary) -> void:
	var pack: Dictionary = packs.get(one.cell, {})
	if pack.is_empty():
		return
	pack.bold -= 0.4
	var left := members(one.cell)
	if left.size() <= pack.full * 0.67 and not left.is_empty():
		_leave(pack, left, AWAY * 3.0)


## A loud noise takes some of their courage.
func noise(at: Vector3, reach: float) -> void:
	for one in animals:
		if one.mood != "dead" and one.at.distance_to(at) < reach and reach > 50.0 and packs.has(one.cell) and packs[one.cell].mood != "leave":
			_leave(packs[one.cell], members(one.cell), 120.0)


func _bearing(one: Dictionary) -> String:
	return {watch = "alert", circle = "alert", test = "attack", leave = "flee"}.get(one.mood, "rest" if one.mood == "roam" and one.speed < 0.1 and one.wait > 9.0 else "walk")
