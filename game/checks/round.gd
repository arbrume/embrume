## Going around the world: a loaded boat crosses the seam both ways, and two boats touch across it.
##
## Run with `--fixed-fps 30 -- --new --who=man --script=res://checks/round.gd`, as it
## compares single frames; add `--pictures=FOLDER` to see it,
## and `--parts=still,east,west,touch,downwind,lanes,drift` for some parts.
extends "res://checks/play.gd"

## Deep and empty places on the seam, in meters south of the equator: among the west winds, and
## among the trades, which carry a boat back to the west.
const COLD := -4700.0
const WARM := -1500.0

var _half := 0.0
var _row := COLD
## A wind that holds while boats are measured; none when infinite.
var _steady := Vector2.INF


func _physics_process(_delta: float) -> void:
	if _steady.is_finite():
		game.sky.wind = _steady


func run(main: Node) -> void:
	called = "round"
	parts = ["still", "east", "west", "touch", "downwind", "lanes", "drift"]
	process_physics_priority = -10
	_half = EmbrumeWorld.size().x * 0.5
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	super.run(main)


## Goes aboard a boat with a load, `off` meters east of the seam, on the side it is told from.
func put_to_sea(kind: String, off: float, east: bool, yaw: float) -> Boat:
	var at := Vector3(EmbrumeWorld.wrap(_half + off), 0, _row)
	if east and at.x > 0.0:
		at.x -= 2.0 * _half
	at.y = game.landscape.sea_height(at.x, at.z, game.time) - 0.4
	game.player.position = at
	var boat: Boat = game.crafting.launch(kind, Pieces.OAK, at, yaw)
	return boat


func blow(hours: float) -> void:
	game.sky.hours = hours
	game.sky.settle(game.player.position)
	game.landscape.sea.blow(game.sky.weather.at(game.player.position.x, _row, hours).wind, 6000.0)


## An hour in the days to come with a wind of some strength that blows east or west, and some clouds.
func wind_to(east: float) -> float:
	var best := 0.0
	var score := -INF
	for k in 2400:
		var hour := k * 0.5
		if fposmod(hour, 24.0) < 9.0 or fposmod(hour, 24.0) > 16.0:
			continue
		var w: Dictionary = game.sky.weather.at(_half, _row, hour)
		var worth: float = -absf(w.wind.x * east - 9.0) - absf(w.wind.y) - 6.0 * absf(w.cover - 0.5)
		if worth > score:
			score = worth
			best = hour
	return best


func shot() -> Image:
	var image := get_viewport().get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	return image


## Mean and largest difference of two pictures, in 255ths; the largest is that of blocks of 8 pixels.
static func unlike(a: Image, b: Image) -> Vector2:
	var small := [a, b].map(func(i: Image) -> PackedByteArray:
		var copy: Image = i.duplicate()
		copy.resize(i.get_width() / 8, i.get_height() / 8, Image.INTERPOLATE_BILINEAR)
		return copy.get_data())
	var most := 0
	for k in small[0].size():
		most = maxi(most, absi(small[0][k] - small[1][k]))
	return Vector2(a.compute_image_metrics(b, false).mean, most)


## The same moment from both sides of the seam.
func still() -> void:
	blow(wind_to(1.0))
	var boat := put_to_sea("karve", 1.0, false, 0.7)
	# Furled: the fine weave of the cloth flickers with the antialiasing.
	boat.sail = 0.0
	game.player.bag["stone"] = 20
	game.player.board(boat)
	var other: Boat = game.crafting.launch("dugout", Pieces.OAK, Vector3(EmbrumeWorld.wrap(_half + 14.0), 0.0, _row - 12.0), 0.3)
	await wait(4.0)
	check(absf(other.global_position.x - boat.global_position.x) < 60.0, "a boat across the seam lies %.0f m away" % other.global_position.distance_to(boat.global_position))
	for turn: float in [0.0, 1.6, 3.1]:
		game.player.yaw = turn
		Engine.time_scale = 1.0
		await wait(0.6)
		Engine.time_scale = 0.0
		for k in 90:
			await get_tree().process_frame
		var first := shot()
		for k in 64:
			await get_tree().process_frame
		var again := shot()
		var surf: float = game.landscape.sea_height(boat.global_position.x + 3.0, _row, game.time)
		var side := -signf(game.player.position.x)
		game.crossing.pass_seam(Vector3(side * 2.0 * _half, 0, 0))
		game.crossing.advance()
		await get_tree().process_frame
		await get_tree().process_frame
		var jumped := shot()
		for k in 62:
			await get_tree().process_frame
		var after := shot()
		var usual := unlike(first, again)
		var next := unlike(again, jumped)
		var now := unlike(again, after)
		print("looking %.1f: usual %.2f most %.0f; just after %.2f most %.0f; settled %.2f most %.0f" % [turn, usual.x, usual.y, next.x, next.y, now.x, now.y])
		check(now.x < usual.x + 0.4 and next.x < usual.x + 1.0, "the picture stays")
		check(absf(game.landscape.sea_height(boat.global_position.x + 3.0, _row, game.time) - surf) < 0.02, "the waves stay")
		if folder != "":
			again.save_png("%s/still-%.0f-before.png" % [folder, turn])
			jumped.save_png("%s/still-%.0f-jump.png" % [folder, turn])
			after.save_png("%s/still-%.0f-after.png" % [folder, turn])
	Engine.time_scale = 1.0
	clear()


func clear() -> void:
	if game.player.boat:
		game.player.leave()
	game.player.bag.clear()
	for boat: Boat in game.crafting.boats:
		boat.queue_free()
	game.crafting.boats.clear()


## Sails over the seam, and compares every frame with the one before it.
func pass_over(east: float) -> void:
	_row = COLD if east > 0.0 else WARM
	blow(wind_to(east))
	var boat := put_to_sea("karve", -8.0 * east, east < 0.0, -PI / 2 * east)
	boat.sail = 1.0
	boat.linear_velocity = Vector3(3.0 * east, 0, 0)
	game.player.bag["stone"] = 20
	game.player.board(boat)
	game.player.yaw = 0.4
	await wait(1.5)
	var load_mass := boat.load_mass
	var was := {}
	var last: Image
	var frames: Array[Dictionary] = []
	var at_jump := -1
	for k in 2000:
		await get_tree().process_frame
		var now := {
			x = boat.global_position.x, y = boat.global_position.y, speed = boat.linear_velocity, tilt = boat.global_basis.y,
			wind = game.sky.wind, eye = game.camera.global_position - boat.global_position,
			wave = game.landscape.sea_height(boat.global_position.x + 4.0, _row, game.time), surf = game.landscape._here.surf, cover = game.sky.here.cover,
		}
		var image := shot()
		if not was.is_empty():
			var step := {
				way = absf(EmbrumeWorld.gap(was.x, now.x)), y = absf(now.y - was.y), speed = (now.speed - was.speed).length(), tilt = (now.tilt - was.tilt).length(),
				wind = (now.wind - was.wind).length(), eye = (now.eye - was.eye).length(), wave = absf(now.wave - was.wave),
				sound = absf(now.surf - was.surf) + absf(now.cover - was.cover), picture = unlike(last, image).x,
			}
			frames.append(step)
			if absf(now.x - was.x) > _half:
				at_jump = frames.size() - 1
		was = now
		last = image
		if at_jump >= 0 and frames.size() > at_jump + 40:
			break
	check(at_jump > 40, "the boat passed the seam to the %s" % ("east" if east > 0.0 else "west"))
	if at_jump < 0:
		clear()
		return
	check(absf(boat.global_position.x) <= _half + 10.0 and signf(boat.global_position.x) == -east, "it is on the other side, at %.1f" % boat.global_position.x)
	check(game.player.boat == boat and boat.load_mass == load_mass and game.player.has("stone", 20), "crew and load came along")
	for key: String in frames[0]:
		var usual := 0.0
		for k in range(maxi(at_jump - 40, 0), at_jump + 41):
			if absi(k - at_jump) > 1 and k < frames.size():
				usual = maxf(usual, frames[k][key])
		var here := maxf(frames[at_jump][key], frames[at_jump + 1][key])
		check(here <= usual * 1.25 + 0.002, "%s: %.4f a frame there, at most %.4f about it" % [key, here, usual])
	var least := INF
	for k in range(at_jump - 20, at_jump + 21):
		least = minf(least, frames[k].way if absi(k - at_jump) > 1 else INF)
	check(minf(frames[at_jump].way, frames[at_jump + 1].way) > least * 0.8 - 0.002, "the boat does not halt there: %.4f a frame, at least %.4f about it" % [frames[at_jump].way, least])
	await picture("sail-%s" % ("east" if east > 0.0 else "west"))
	clear()
	_row = COLD


func east() -> void:
	await pass_over(1.0)


func west() -> void:
	await pass_over(-1.0)


## Two boats beside each other push apart in the same way over the seam as in the middle of a sea.
func touch() -> void:
	blow(wind_to(1.0))
	var ends := []
	for middle: float in [_half, _half - 1500.0]:
		var pair: Array[Boat] = []
		game.player.position = Vector3(EmbrumeWorld.wrap(middle - 1.0), 0, _row)
		for side: float in [-1.0, 1.0]:
			var at := Vector3(EmbrumeWorld.wrap(middle + side * 0.95), -0.3, _row)
			at.y += game.landscape.sea_height(at.x, at.z, game.time)
			pair.append(game.crafting.launch("karve", Pieces.OAK, at, 0.0))
		game.player.board(pair[0])
		await get_tree().physics_frame
		var a := Contacts.between(pair[0], pair[1])
		var b := Contacts.between(pair[1], pair[0])
		check(not a.is_empty() and not b.is_empty() and (a.force + b.force).length() < 0.02 * a.force.length(), "equal and opposite forces: %s and %s" % [a.get("force"), b.get("force")])
		await wait(5.0)
		var apart := pair[1].global_position - pair[0].global_position
		ends.append(Vector2(apart.x, apart.z).length())
		check(ends[-1] > 2.1 and ends[-1] < 20.0, "%.1f m apart about x = %.0f after five seconds" % [ends[-1], middle])
		await picture("touch-%.0f" % middle)
		clear()
		await wait(0.2)


## A place on a row with 40 m of water and more for 1200 m to the east and west.
func open_sea(z: float) -> Vector3:
	for k in 300:
		var x := EmbrumeWorld.wrap(k * 109.0)
		var deep := true
		for j in range(-12, 13):
			deep = deep and game.world.height(EmbrumeWorld.wrap(x + j * 100.0), z) < -40.0
		if deep:
			return Vector3(x, 0, z)
	return Vector3.INF


## Speed over the ground of the sailing boat before a steady wind along the row, in meters per second.
func run_before(at: Vector3, wind: float) -> float:
	_steady = Vector2(wind, 0)
	game.landscape.sea.blow(_steady, 6000.0)
	game.player.position = at
	at.y = game.landscape.sea_height(at.x, at.z, game.time) - 0.4
	var way := -PI / 2 * signf(wind)
	var boat: Boat = game.crafting.launch("karve", Pieces.OAK, at, way)
	boat.sail = 1.0
	game.player.board(boat)
	boat.linear_velocity = Vector3(2.5 * signf(wind), 0, 0)
	var from := 0.0
	for k in 60 * 25:
		await get_tree().physics_frame
		game.landscape.sea.blow(_steady, 1.0)
		boat.rudder = clampf(-3.0 * angle_difference(boat.global_rotation.y, way), -1.0, 1.0)
		if k == 60 * 10:
			from = boat.global_position.x
	var speed: float = EmbrumeWorld.gap(from, boat.global_position.x) / 15.0
	clear()
	return speed


## Lets the game run four times as fast, with steps of the same length.
func hurry(times: int) -> void:
	Engine.time_scale = times
	Engine.physics_ticks_per_second = 60 * times
	Engine.max_physics_steps_per_frame = 8 * times


## Without a current, at 31 degrees: the table in `embrume_world::current`.
func downwind() -> void:
	hurry(4)
	var calm := open_sea(-3400.0)
	for wind: float in [4.0, 6.0, 8.0, 10.0, 12.0]:
		print("wind %.0f m/s: %.2f m/s through the water" % [wind, await run_before(calm, wind)])
	hurry(1)
	_steady = Vector2.INF


## The way around the world before the wind takes less time towards the poles, as on a sphere.
func lanes() -> void:
	hurry(4)
	var paces: Array[float] = []
	for z: float in [600.0, -1800.0, -4400.0, -5700.0, 6200.0, -6600.0]:
		var at := open_sea(z)
		if not at.is_finite():
			print("no open sea at %.0f" % z)
			continue
		var lat: float = game.world.latitude(z).x
		var speed := await run_before(at, EmbrumeWeather.belt(z))
		paces.append(absf(speed) * cos(deg_to_rad(lat)))
		print("latitude %.0f: wind %.1f, current %.1f, %.2f m/s over the ground, %.1f minutes around, times cosine %.2f" % [
			lat, EmbrumeWeather.belt(z), game.world.current(at.x, z), speed, 2.0 * _half / absf(speed) / 60.0, paces[-1]])
	check(paces.max() / paces.min() < 1.15, "the way around shrinks with the cosine of the latitude, within %.0f %%" % (100.0 * (paces.max() / paces.min() - 1.0)))
	hurry(1)
	_steady = Vector2.INF


func drift() -> void:
	# A swimmer drifts with the water.
	var there := open_sea(-5700.0)
	there.y = -1.4
	game.player.position = there
	await wait(6.0)
	check(EmbrumeWorld.gap(there.x, game.player.position.x) > 5.0, "a swimmer drifts %.1f m in 6 s" % EmbrumeWorld.gap(there.x, game.player.position.x))
	game.player.yaw = -PI / 2
	game.player.pitch = -0.25
	await picture("swim")
	blow(wind_to(1.0))
	for z: float in [-5700.0, 600.0]:
		var spot := open_sea(z)
		var boat: Boat = game.crafting.launch("karve", Pieces.OAK, spot, 0.0)
		game.player.position = spot
		game.player.board(boat)
		game.player.pitch = -0.2
		await wait(3.0)
		await picture("current-%.0f" % z)
		clear()
