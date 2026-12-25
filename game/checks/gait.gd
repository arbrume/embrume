## Measures how the castaway walks: how far resting feet slide, how far they float or sink, how
## long the body takes to follow the keys, and what it costs.
##
## Run with `-- --new --script=res://checks/gait.gd --who=man`; `--parts=walk,run_fast,slope` plays a
## part. With `--write-movie FILM.avi --fixed-fps 30` and `--film` the camera stands at the side,
## and nothing else is measured.
extends "res://checks/play.gd"

## The ball of a foot at the ground is lower than this over where it stands, in meters.
const LOW := 0.04

var film := false
var _slides: Array[float] = []
var _off: Array[float] = []
var _paces: Array[float] = []
var _balls: Array[int] = []
var _bones: Skeleton3D
var _start := [Vector3.ZERO, Vector3.ZERO]
var _down := [false, false]
var _way := [0.0, 0.0]
var _last := [Vector3.ZERO, Vector3.ZERO]
var _sole := 0.0
var _measuring := false
var _from := 0
var _flat := Vector3.ZERO
var _lens := Vector3.INF
var _costs: Array[float] = []


func _init() -> void:
	called = "gait"
	parts = ["idle", "walk", "run_fast", "turns", "sides", "slope", "stairs", "jump", "answer", "cost"]


func run(main: Node) -> void:
	film = "--film" in OS.get_cmdline_user_args()
	game = main
	main.menu.values.third = true
	main.sky.hours = 10.0
	main.sky.speed = 0.0
	main.hud.visible = not film
	main.thoughts.said.assign(Thoughts.LINES.keys())
	main.player.bag.clear()
	_bones = main.player.body.find_children("*", "Skeleton3D", true, false)[0]
	for e: String in ["ball_l", "ball_r"]:
		_balls.append(_bones.find_bone(e))
	_sole = _bones.get_bone_global_rest(_balls[0]).origin.y
	_flat = clearing(12.0)
	process_priority = 10
	await super(main)


func ground(at: Vector3) -> float:
	var player: Player = game.player
	var foot := Vector3(at.x, player.position.y, at.z)
	var building: Building = game.crafting.building
	var low: float = game.landscape.forest.stand(foot).y
	return building.foothold(foot, low) if building.has_method("foothold") else building.stand(foot, low)


func _process(delta: float) -> void:
	var player: Player = game.player if game else null
	if player == null or _bones == null:
		return
	player.health = 100.0
	player.stamina = 100.0
	if film and _lens.is_finite():
		game.camera.global_position = player.position + _lens
		game.camera.look_at(player.position + Vector3(0, 0.85, 0))
	if not _measuring:
		return
	var high := [0.0, 0.0]
	var at := [Vector3.ZERO, Vector3.ZERO]
	for k in 2:
		at[k] = _bones.global_transform * _bones.get_bone_global_pose(_balls[k]).origin
		high[k] = at[k].y - ground(at[k]) - _sole
	var low := [high[0] < LOW, high[1] < LOW]
	var slower := int(at[1].distance_to(_last[1]) < at[0].distance_to(_last[0]))
	for k in 2:
		# Of the feet at the ground, the one that moves less bears the weight.
		var rests: bool = low[k] and (k == slower or not low[1 - k])
		if rests:
			_off.append(high[k])
		if rests and _down[k]:
			var slid := Vector2(at[k].x - _last[k].x, at[k].z - _last[k].z).length()
			_way[k] += slid
			_paces.append(slid / delta)
		elif _down[k]:
			_slides.append(_way[k])
			_way[k] = 0.0
		_down[k] = rests
		_last[k] = at[k]


func begin() -> void:
	_slides.clear()
	_off.clear()
	_paces.clear()
	_down = [false, false]
	_way = [0.0, 0.0]
	_measuring = not film
	_from = Engine.get_frames_drawn()


func result(what: String) -> void:
	_measuring = false
	if film:
		print("film: %s %d %d" % [what.replace(" ", "_"), _from, Engine.get_frames_drawn()])
		return
	for k in 2:
		if _down[k]:
			_slides.append(_way[k])
	_slides.sort()
	_off.sort()
	_paces.sort()
	if _slides.is_empty() or _off.is_empty():
		print("      %s: no foot rests" % what)
		return
	print("      %s: the foot that bears slides at %.0f mm/s in the middle, %.0f for 9 of 10 frames; %d rests, %.0f mm each in the middle, %.0f for 9 of 10; ball from the ground %.0f to %.0f mm" % [
		what, _of(_paces, 0.5) * 1000, _of(_paces, 0.9) * 1000, _slides.size(), _of(_slides, 0.5) * 1000, _of(_slides, 0.9) * 1000, _of(_off, 0.05) * 1000, _of(_off, 0.95) * 1000])


func _of(sorted: Array[float], share: float) -> float:
	return sorted[mini(int(sorted.size() * share), sorted.size() - 1)] if not sorted.is_empty() else 0.0


func hold(keys: Array, seconds: float) -> void:
	for k: String in keys:
		Input.action_press(k)
	await wait(seconds)
	for k: String in keys:
		Input.action_release(k)


func set_out(at: Vector3, yaw: float) -> void:
	var player: Player = game.player
	stand(at)
	player.yaw = yaw
	player.pitch = -0.1
	player._facing = yaw
	if film:
		_lens = Vector3(cos(yaw), 0, -sin(yaw)) * 4.2 + Vector3(0, 1.1, 0)
	await wait(0.8)


func idle() -> void:
	await set_out(_flat, 0.0)
	await picture("idle")
	begin()
	await wait(2.0)
	for k in 40:
		game.player.yaw += 0.08
		await get_tree().process_frame
	await wait(1.0)
	result("standing")


func walk() -> void:
	await set_out(_flat + Vector3(0, 0, 6), 0.0)
	begin()
	await hold(["forward"], 5.0)
	await wait(1.0)
	result("walking, start and stop")


func run_fast() -> void:
	await set_out(_flat + Vector3(0, 0, 10), 0.0)
	begin()
	await hold(["forward", "run"], 4.0)
	await wait(1.0)
	result("running, start and stop")


func turns() -> void:
	await set_out(_flat, 0.0)
	begin()
	for keys: Array in [["forward"], ["right"], ["back"], ["left", "back"], ["forward"], ["left"]]:
		await hold(keys, 0.9)
	await wait(0.6)
	result("turning at a walk")
	begin()
	for keys: Array in [["forward", "run"], ["right", "run"], ["back", "run"], ["left", "run"]]:
		await hold(keys, 1.0)
	await wait(0.6)
	result("turning at a run")


## Through the eyes: the shadow walks sideways and back.
func sides() -> void:
	await set_out(_flat, 0.0)
	game.menu.values.third = film
	begin()
	for keys: Array in [["right"], ["left"], ["back"], ["forward", "left"], ["back", "right"]]:
		await hold(keys, 1.2)
	await wait(0.5)
	result("sideways and back, through the eyes")
	game.menu.values.third = true


## A slope of about 20 to 28 degrees without trunks, near the first beach.
func slope() -> void:
	var best := Vector3.INF
	var bend := 0.2
	for k in 20000:
		var p: Vector3 = _flat + Vector3(cos(k * 2.4), 0, sin(k * 2.4)) * sqrt(k) * 6.0
		var up: Vector3 = game.world.normal(p.x, p.z)
		if up.y < 0.88 or up.y > 0.94 or game.world.height(p.x, p.z) < 4.0:
			continue
		var worst := 0.0
		for j in 8:
			var q := p + Vector3(cos(j * TAU / 8), 0, sin(j * TAU / 8)) * 4.5
			worst = maxf(worst, game.world.normal(q.x, q.z).distance_to(up))
		if worst < bend and game.world.trees_near(p.x, p.z, 5.5).is_empty():
			best = p
			bend = worst
	if not best.is_finite():
		check(false, "a slope to walk on")
		return
	var up: Vector3 = game.world.normal(best.x, best.z)
	var climb := atan2(up.x, up.z)
	var ways := {"up the slope": climb, "along the slope": climb + PI / 2, "down the slope": climb + PI}
	for way: String in ways:
		var yaw: float = ways[way]
		await set_out(best + Basis(Vector3.UP, yaw) * Vector3(0, 0, 4.0), yaw)
		if way == "up the slope":
			await picture("slope_stand")
		begin()
		await hold(["forward"], 3.0)
		await wait(0.6)
		result("%s of %.0f degrees" % [way, rad_to_deg(acos(up.y))])


func stairs() -> void:
	var building: Building = game.crafting.building
	var at := _flat + Vector3(0, 0, -3)
	at.y = game.world.height(at.x, at.z)
	if building.houses.is_empty():
		var pieces := [["floor", 0, 0, 0, 0, 0], ["floor", 0, 0, -1, 0, 0], ["stairs", 0, 0, 0, 0, 0]]
		for post: Array in [[0, -1, 0], [0, 0, 0], [0, -1, 1], [1, -1, 1]]:
			pieces.append(["frame", post[0], 0, post[1], post[2], 0])
		pieces.append(["floor", 0, 2, -1, 0, 0])
		building.restore([{at = [at.x, at.y + 0.1, at.z], yaw = 0.0, pieces = pieces}])
	await get_tree().process_frame
	var foot := Vector3.INF
	var into := 0.0
	for piece in building.near(at):
		if piece.kind == "stairs":
			foot = piece.at * Vector3(0, 0, 1.0)
			into = piece.at.basis.get_euler().y
	if not foot.is_finite():
		check(false, "stairs to climb")
		return
	await set_out(foot + Basis(Vector3.UP, into) * Vector3(0, 0, 1.6), into)
	# No further than the floor above, whose edges are open.
	begin()
	await _climb(foot.y + 1.0)
	result("up the stairs")
	await picture("stairs")
	game.player.yaw += PI
	begin()
	await _climb(foot.y)
	result("down the stairs")


## Ahead to a height, and a little further.
func _climb(to: float) -> void:
	var player: Player = game.player
	var up := player.position.y < to
	Input.action_press("forward")
	for k in 600:
		await get_tree().process_frame
		if (player.position.y > to + 0.9) if up else (player.position.y < to + 0.15):
			break
	await wait(0.35)
	Input.action_release("forward")
	await wait(0.6)


func jump() -> void:
	await set_out(_flat + Vector3(0, 0, 5), 0.0)
	for keys: Array in [[], ["forward"], ["forward", "run"]]:
		for k: String in keys:
			Input.action_press(k)
		await wait(0.6)
		Input.action_press("jump")
		await wait(0.1)
		Input.action_release("jump")
		await wait(1.3)
		for k: String in keys:
			Input.action_release(k)
		await wait(0.4)


## Time from a key to the movement of the player, of the pelvis and of a foot.
func answer() -> void:
	if film:
		return
	var player: Player = game.player
	var pelvis := _bones.find_bone("pelvis")
	for way: String in ["start", "back"]:
		await set_out(_flat, 0.0)
		if way == "back":
			Input.action_press("forward")
			await wait(1.5)
			Input.action_release("forward")
		var from := player.position
		var feet: Array[Vector3] = []
		for b in _balls:
			feet.append(_bones.global_transform * _bones.get_bone_global_pose(b).origin)
		var side := 1.0 if way == "back" else -1.0
		var went := {}
		Input.action_press("back" if way == "back" else "forward")
		var since := Time.get_ticks_usec()
		var frames := 0
		var furthest := from.z * side
		while went.size() < 3 and frames < 240:
			await get_tree().process_frame
			frames += 1
			var now := (Time.get_ticks_usec() - since) / 1000.0
			furthest = minf(furthest, player.position.z * side)
			if not went.has("player") and player.position.z * side > furthest + 0.02:
				went.player = now
			var hips: float = (_bones.global_transform * _bones.get_bone_global_pose(pelvis).origin).z
			if not went.has("pelvis") and went.has("player") and absf(hips - player.position.z) < 0.25 and player.position.z * side > furthest + 0.02:
				went.pelvis = now
			for k in 2:
				var at := _bones.global_transform * _bones.get_bone_global_pose(_balls[k]).origin
				if not went.has("foot") and at.distance_to(feet[k]) > 0.05 and (way == "start" or at.z * side > feet[k].z * side + 0.05):
					went.foot = now
		Input.action_release("back" if way == "back" else "forward")
		print("      from the key (%s): %s ms, in %d frames" % [way, went, frames])
		await wait(0.5)


## The time the body takes in a frame.
func cost() -> void:
	if film:
		return
	var player: Player = game.player
	await set_out(_flat, 0.0)
	for way: String in ["standing", "walking", "running"]:
		if way != "standing":
			Input.action_press("forward")
		if way == "running":
			Input.action_press("run")
		await wait(0.5)
		var times: Array[float] = []
		for k in 90:
			await get_tree().process_frame
			var since := Time.get_ticks_usec()
			player._pose(0.0001)
			times.append(Time.get_ticks_usec() - since)
		times.sort()
		print("      the body, %s: %.0f µs in the middle, %.0f at most of 90" % [way, times[45], times[89]])
		Input.action_release("forward")
		Input.action_release("run")
		player.position = _flat
		await wait(0.3)
