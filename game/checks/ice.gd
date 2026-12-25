## The ice at both ends of the world: no boat passes, a swimmer climbs a floe and walks on it,
## and the icebergs stand in a walker's way. Pictures from the air of the world and its islands.
##
## Run with `-- --new --script=res://checks/ice.gd`; add `--parts=look,air --pictures=FOLDER` for
## the pictures, and `--eyes=NAME:x:height:z:yaw:pitch,...` for other ones (yaw 0 looks north).
extends "res://checks/play.gd"

## From the open water into the ice, from a low boat and from above.
const LOOKS := {
	"north_far": [-2000, 4, -6300, 0, 1], "north_edge": [-2000, 3, -6900, 10, 0], "north_air": [-2000, 220, -6500, 15, -14],
	"south_edge": [3000, 3, 6950, 180, 0], "south_air": [3000, 300, 6500, 160, -14], "seam_air": [16200, 260, -6700, 20, -12],
	"shelf": [-2000, 60, -7750, 60, -8],
}
## The islands of `islands.rs`, seen from the south or from the side of the equator.
const ISLANDS := {
	"first": [-1200, 900, -2300, 0, -20], "boreal": [6200, 900, -4100, 0, -20], "dry": [-8200, 900, -300, 0, -20],
	"tropics": [5600, 1100, 3400, 0, -20], "south": [8300, 900, 2300, 180, -20], "ice_shore": [-5600, 900, 4300, 180, -20],
}


func run(main: Node) -> void:
	parts = ["boats", "swim"]
	called = "ice"
	await super(main)


func eye(views: Dictionary) -> void:
	game.playing = false
	game.hud.visible = false
	game.sky.speed = 0.0
	game.player.visible = false
	game.player.put_away()
	for key: String in views:
		var v: Array = views[key]
		game.camera.global_position = Vector3(float(v[0]), float(v[1]), float(v[2]))
		game.camera.rotation_degrees = Vector3(float(v[4]), -float(v[3]), 0)
		game.sky.hours = _fair(game.camera.global_position, 11.0)
		await wait(0.1)
		while not game.landscape.ice.settled(game.camera.global_position):
			await get_tree().process_frame
		await game.picture("%s/%s.png" % [folder, key])


## The day with the least cloud, rain and fog at that hour.
func _fair(at: Vector3, hour: float) -> float:
	var best := hour
	var score := INF
	for day in 60:
		var w: Dictionary = game.sky.weather.at(at.x, at.z, day * 24.0 + hour)
		var bad: float = absf(w.cover - 0.25) + 5.0 * w.rain + 5.0 * w.fog
		if bad < score:
			score = bad
			best = day * 24.0 + hour
	return best


func look() -> void:
	await eye(LOOKS)


func air() -> void:
	await eye(ISLANDS)


func eyes() -> void:
	var views := {}
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--eyes="):
			for one in argument.trim_prefix("--eyes=").split(","):
				var v := one.split(":")
				views[v[0]] = Array(v).slice(1)
	await eye(views)


## The nearest open water to the ice at a longitude: `side` is -1 in the north.
func _open(x: float, side: float) -> Vector3:
	var ice: EmbrumeIce = game.landscape.ice._ice
	for k in 400:
		var z := side * (7500.0 - k * 5.0)
		var free: bool = game.world.height(x, z) < -8.0
		for far in 12:
			free = free and ice.touch(x, z - side * far * 8.0, 6.0, true).y <= 0.0
		if free:
			return Vector3(x, 0, z)
	return Vector3.INF


## Drives boats at the ice for half a minute, pushed as hard as a good wind does.
func boats() -> void:
	var ice: EmbrumeIce = game.landscape.ice._ice
	var fleet: Array = []
	for k in 8:
		var side := -1.0 if k % 2 else 1.0
		var at := _open(-15500.0 + k * 4000.0, side)
		if at == Vector3.INF:
			continue
		var boat: Boat = game.crafting.launch("karve" if k % 3 else "dugout", Pieces.OAK, at + Vector3(0, 0.3, 0), PI if side > 0.0 else 0.0)
		fleet.append([boat, side, at])
	check(fleet.size() == 8, "open water before the ice at 8 longitudes")
	var deepest := -INF
	var fastest := 0.0
	for k in 60:
		await wait(0.5)
		for one: Array in fleet:
			var boat: Boat = one[0]
			boat.paddle = 1.0
			boat.apply_central_impulse(-boat.global_basis.z * boat.mass * 0.6)
			boat.rudder = sin(k * 0.3)
			deepest = maxf(deepest, ice.inside(boat.global_position.x, boat.global_position.z))
			fastest = maxf(fastest, boat.linear_velocity.length())
	var stuck := 0
	for one: Array in fleet:
		var boat: Boat = one[0]
		var way: float = (boat.global_position.z - one[2].z) * float(one[1])
		stuck += int(boat.global_position.y > -2.0 and boat.global_position.y < 2.0)
		print("      %s at %s went %.0f m in, %.0f m before the shelf, %.1f m/s" % [boat.kind, one[2], way,
				-ice.inside(boat.global_position.x, boat.global_position.z), boat.linear_velocity.length()])
	check(deepest < -5.0, "no boat reached the shelf, %.0f m at the nearest" % -deepest)
	check(stuck == fleet.size() and fastest < 12.0, "all still float, at %.1f m/s at most" % fastest)


## Swims to a floe, climbs it, walks, and is stopped by the cliff of the shelf.
func swim() -> void:
	var player: Player = game.player
	var ice: Ice = game.landscape.ice
	var floe := Vector4.ZERO
	for k in 4000:
		var at := Vector2(-3000.0 + 7.0 * (k % 100), -6950.0 - 7.0 * (k / 100))
		floe = ice._ice.floe(at.x, at.y)
		if floe.z > 8.0 and game.world.height(floe.x, floe.y) < -6.0:
			break
	check(floe.z > 8.0, "a floe to climb, at %s" % floe)
	player.position = Vector3(floe.x, -1.4, floe.y + floe.z + 3.0)
	player.velocity = Vector3.ZERO
	for k in 200:
		await get_tree().process_frame
		player.yaw = atan2(player.position.x - floe.x, player.position.z - floe.y)
		player.stamina = 80.0
		player.warmth = 80.0
		Input.action_press("forward")
		if Vector2(player.position.x - floe.x, player.position.z - floe.y).length() < 2.0:
			break
		await wait(0.05)
	Input.action_release("forward")
	await wait(0.6)
	check(absf(player.position.y - ice.top(player.position)) < 0.1 and not player.swimming, "stands on the floe at %.2f m" % player.position.y)
	check(game.landscape.footing(player.position) == "snow", "feet in the snow")
	await picture("on_a_floe")
	var place: Vector3 = Vector3.INF
	for k in 300:
		if ice._ice.inside(-2000.0, -7000.0 - k * 5.0) > -12.0:
			place = Vector3(-2000.0, -1.4, -7000.0 - k * 5.0)
			break
	player.position = place
	player.yaw = 0.0
	for k in 40:
		player.stamina = 80.0
		player.warmth = 80.0
		Input.action_press("forward")
		await wait(0.1)
	Input.action_release("forward")
	check(player.position.y < 3.0 and ice._ice.inside(player.position.x, player.position.z) < 0.0, "the cliff stops a swimmer, at %s" % player.position)
	await picture("under_the_cliff")
