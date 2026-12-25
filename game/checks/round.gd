## Going around the world: a loaded boat crosses the seam both ways, and two boats touch across it.
##
## Run with `-- --new --who=man --script=res://checks/round.gd`; add `--pictures=FOLDER` to see it,
## and `--parts=still,east,west,touch` for some parts.
extends "res://checks/play.gd"

## A deep and empty place on the seam, in meters south of the equator, among the west winds.
const ROW := -4700.0

var _half := 0.0


func run(main: Node) -> void:
	called = "round"
	parts = ["still", "east", "west", "touch"]
	_half = EmbrumeWorld.size().x * 0.5
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	super.run(main)


## Goes aboard a boat with a load, `off` meters east of the seam, on the side it is told from.
func put_to_sea(kind: String, off: float, east: bool, yaw: float) -> Boat:
	var at := Vector3(EmbrumeWorld.wrap(_half + off), 0, ROW)
	if east and at.x > 0.0:
		at.x -= 2.0 * _half
	at.y = game.landscape.sea_height(at.x, at.z, game.time) - 0.4
	game.player.position = at
	var boat: Boat = game.crafting.launch(kind, Pieces.OAK, at, yaw)
	return boat


func blow(hours: float) -> void:
	game.sky.hours = hours
	game.sky.settle(game.player.position)
	game.landscape.sea.blow(game.sky.weather.at(game.player.position.x, ROW, hours).wind, 6000.0)


## An hour in the days to come with a wind of some strength that blows east or west, and some clouds.
func wind_to(east: float) -> float:
	var best := 0.0
	var score := -INF
	for k in 2400:
		var hour := k * 0.5
		if fposmod(hour, 24.0) < 9.0 or fposmod(hour, 24.0) > 16.0:
			continue
		var w: Dictionary = game.sky.weather.at(_half, ROW, hour)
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
	boat.sail = 1.0
	game.player.bag["stone"] = 20
	game.player.board(boat)
	var other: Boat = game.crafting.launch("dugout", Pieces.OAK, Vector3(EmbrumeWorld.wrap(_half + 14.0), 0.0, ROW - 12.0), 0.3)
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
		var surf: float = game.landscape.sea_height(boat.global_position.x + 3.0, ROW, game.time)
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
		check(absf(game.landscape.sea_height(boat.global_position.x + 3.0, ROW, game.time) - surf) < 0.02, "the waves stay")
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
	for k in 3000:
		await get_tree().process_frame
		var now := {
			x = boat.global_position.x, y = boat.global_position.y, speed = boat.linear_velocity, tilt = boat.global_basis.y,
			wind = game.sky.wind, eye = game.camera.global_position - boat.global_position,
			wave = game.landscape.sea_height(boat.global_position.x + 4.0, ROW, game.time), surf = game.landscape._here.surf, cover = game.sky.here.cover,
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
	await picture("sail-%s" % ("east" if east > 0.0 else "west"))
	clear()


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
		game.player.position = Vector3(EmbrumeWorld.wrap(middle - 1.0), 0, ROW)
		for side: float in [-1.0, 1.0]:
			var at := Vector3(EmbrumeWorld.wrap(middle + side * 0.95), -0.3, ROW)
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
