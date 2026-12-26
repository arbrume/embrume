## Walks the animals over uneven ground at every pace, measures how well their feet hold, and films them.
##
## Run with `-- --new --script=res://checks/gaits.gd --parts=hold,film,look,cost --animals=KIND`, a kind of `Deer.ALL`
## `Bear.ALL` or `Beasts.ALL`, or `all`. `--pictures=FOLDER` keeps the pictures of the film, `--paces=1,4` its speeds
## in m/s, `--acts=NAME,NAME` the actions of a bear.
extends "res://checks/play.gd"

## Pictures per second of a film.
const RATE := 30.0

var _kinds: PackedStringArray = ["red_deer"]
var _paces: PackedStringArray = []
var _acts: PackedStringArray = []
var _side := 1.0


func _init() -> void:
	called = "gaits"
	parts = ["hold"]


func run(main: Node) -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--animals="):
			_kinds = argument.trim_prefix("--animals=").split(",")
		elif argument.begins_with("--paces="):
			_paces = argument.trim_prefix("--paces=").split(",")
		elif argument.begins_with("--acts="):
			_acts = argument.trim_prefix("--acts=").split(",")
	if _kinds[0] == "all":
		_kinds = PackedStringArray(Deer.ALL.keys() + Bear.ALL.keys() + Beasts.ALL.keys())
	await super(main)


func _animal(kind: String) -> Node3D:
	if not Deer.ALL.has(kind):
		var bear := Bear.new()
		game.herds.add_child(bear)
		bear.setup(kind, game.world)
		return bear
	var node := Deer.new()
	game.herds.add_child(node)
	node.setup(kind, true, game.world)
	return node


## Open ground that rises and falls between `low` and `high` meters per meter over `room` meters.
func _hillside(room: float, low: float, high: float, bare := false) -> Vector3:
	for k in 60000:
		var p: Vector3 = game.crafting.home + Vector3(cos(k * 2.4), 0, sin(k * 2.4)) * sqrt(k) * 14.0
		p.y = game.world.height(p.x, p.z)
		if p.y < 1.2 or p.y > 400.0 or game.world.trees_near(p.x, p.z, room).size() > 0 or game.world.ground(p.x, p.z).w > 8.0:
			continue
		if bare and not Herds.BIOMES[game.world.biome(p.x, p.z)] in ["Beach", "Tundra"]:
			continue
		var steep := 0.0
		for j in 8:
			steep += 1.0 - pow(game.world.normal(p.x + cos(j * TAU / 8) * room * 0.6, p.z + sin(j * TAU / 8) * room * 0.6).y, 2.0)
		steep = sqrt(steep / 8.0)
		if steep > low and steep < high:
			return p
	return clearing(room)


## Runs in circles on a hillside, without drawing, and follows every foot that stands.
func hold() -> void:
	var middle := _hillside(14.0, 0.15, 0.35)
	for kind in _kinds:
		var animal := _animal(kind)
		var mover: FourLegs = animal.mover
		var root := sqrt(mover.size)
		var paces: Array = Array(_paces).map(func(p: String) -> float: return float(p))
		if paces.is_empty():
			paces = [0.4, 0.9, 1.5, 2.2, 3.5, 5.0, 7.5, 10.5].map(func(v: float) -> float: return v * root)
		for pace: float in paces:
			var round_by := maxf(4.0, pace * 1.3)
			var way := 0.0
			var slides: Array[float] = []
			var gap := 0.0
			var first := {}
			var spent := 0
			var strides := 0
			var due := 0.0
			var stood := 0
			var planned := 0.0
			var frames := 0
			var delta := 1.0 / 60.0
			for n in 720:
				way += pace * delta / round_by
				var at := middle + Vector3(cos(way), 0, sin(way)) * round_by
				at.y = game.world.height(at.x, at.z)
				var before := Time.get_ticks_usec()
				animal.pose(delta, at, PI - way, "walk")
				spent += Time.get_ticks_usec() - before
				frames += 1
				if n < 180:
					continue
				due += 4.0 * delta / mover._time
				planned += mover._ground * 4.0
				for k in 4:
					stood += int(mover.stands(k))
					if not mover.stands(k):
						if first.has(k):
							slides.append(first[k].slide)
							first.erase(k)
							strides += 1
						continue
					var toe: Vector3 = mover.drawn(k)
					if not first.has(k):
						first[k] = {at = toe, slide = 0.0}
					first[k].slide = maxf(first[k].slide, Vector2(toe.x - first[k].at.x, toe.z - first[k].at.z).length())
					gap = maxf(gap, absf(toe.y - game.world.height(toe.x, toe.z)))
			slides.sort()
			var middle_one: float = slides[slides.size() / 2] if not slides.is_empty() else 0.0
			var worst: float = slides[-1] if not slides.is_empty() else 0.0
			print("      %s %.1f m/s %s: stride %.2f s, %.0f%% on the ground, %.0f%% meant, %d steps of %.0f slide %.1f mm in the middle, %.1f mm at most, off the ground by %.1f mm at most, %.0f us" % [
				kind, pace, mover.gait.get("name", ""), mover._time, stood * 100.0 / (4 * (frames - 180)), planned * 100.0 / (4 * (frames - 180)), strides, due, middle_one * 1000.0, worst * 1000.0, gap * 1000.0, float(spent) / frames])
			check(worst < 0.02, "%s holds its feet at %.1f m/s" % [kind, pace])
			check(absf(strides - due) < maxf(5.0, due * 0.1) and stood > planned * 0.85, "and misses less than one step in ten")
		animal.queue_free()


## Pictures from close by, of the fur and the face.
func look() -> void:
	var from := {side = Vector3(2.6, 1.3, -1.6), back = Vector3(-1.5, 1.9, 1.7), face = Vector3(0.7, 1.15, -2.3)}
	var middle := _hillside(14.0, 0.0, 0.2, true)
	var lens := await _lens(middle)
	for kind in _kinds:
		var animal := _animal(kind)
		for view: String in from:
			for k in 30:
				animal.pose(1.0 / 60.0, middle, 0.0, "walk")
				await get_tree().process_frame
			if animal is Bear:
				animal.comb(from[view].length() * animal.look().size)
			await _shoot(lens, animal, middle + from[view] * (animal.look().size if animal is Bear else 1.0), "%s_%s" % [kind, view])
		animal.queue_free()


## Time on the graphics card for one animal near, at the middle distance and far, against none.
func cost() -> void:
	game.sky.speed = 0.0
	game.landscape.forest.hide()
	var middle := _hillside(14.0, 0.0, 0.2, true)
	var view := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view, true)
	for kind in _kinds:
		var animal := _animal(kind)
		for far: float in [3.0, 12.0, 30.0]:
			stand(middle)
			var at := middle + Vector3(0, 0, -far)
			at.y = game.world.height(at.x, at.z)
			look_at_point(at + Vector3(0, 0.6, 0))
			if animal is Bear:
				animal.comb(far)
			animal.mover.settle(at, 0.8)
			await wait(1.0)
			var took := [[], []]
			# In turns, so that both see the same sky.
			for n in 12:
				animal.visible = n % 2 == 1
				for k in 4:
					await get_tree().process_frame
				for k in 20:
					animal.pose(1.0 / 60.0, at, 0.8, "walk")
					await get_tree().process_frame
					took[n % 2].append(RenderingServer.viewport_get_measured_render_time_gpu(view))
			for list: Array in took:
				list.sort()
			var without: float = took[0][took[0].size() / 2]
			var with_it: float = took[1][took[1].size() / 2]
			print("      %s at %.0f m: %.2f ms with it, %.2f ms without, %.2f ms for it" % [kind, far, with_it, without, with_it - without])
		animal.queue_free()


## Films each animal from the side at every pace, one picture per step of the film.
func film() -> void:
	var middle := _hillside(24.0, 0.05, 0.2, true)
	var lens := await _lens(middle)
	_side = signf(game.sky.sun.global_basis.z.z)
	for kind in _kinds:
		var animal := _animal(kind)
		var number := 0
		for paces in (_paces if not _paces.is_empty() else PackedStringArray([] if not _acts.is_empty() else ["1.0", "3.0", "8.0"])):
			number = await _film_pace(animal, kind, float(paces), middle, lens, number)
		for act in _acts:
			number = await _film_act(animal, kind, act, middle, lens, number)
		animal.queue_free()


## A camera of its own at a place, in the morning and without trees.
func _lens(middle: Vector3) -> Camera3D:
	var player: Player = game.player
	game.hud.visible = false
	game.sky.hours = 10.0
	game.sky.speed = 0.0
	game.landscape.forest.hide()
	stand(middle + Vector3(0, 0, 14))
	var lens := Camera3D.new()
	game.add_child(lens)
	lens.fov = 40.0
	lens.attributes = game.camera.attributes
	player.visible = false
	player.camera = Camera3D.new()
	game.add_child(player.camera)
	lens.make_current()
	game.camera.current = false
	await wait(2.0)
	return lens


func _shoot(lens: Camera3D, animal: Node3D, from: Vector3, name: String) -> void:
	lens.global_position = from
	lens.look_at(animal.global_position + Vector3(0, 0.75 * animal.scale.y, 0))
	game.camera.global_transform = lens.global_transform
	await RenderingServer.frame_post_draw
	if folder != "":
		get_viewport().get_texture().get_image().save_jpg("%s/%s.jpg" % [folder, name], 0.85)


func _film_pace(animal: Node3D, kind: String, pace: float, middle: Vector3, lens: Camera3D, number: int) -> int:
	var seconds := clampf(20.0 / maxf(pace, 0.1), 2.5, 5.0)
	var tall: float = animal.scale.y
	var goes := 0.0
	var x := -minf(pace * seconds * 0.5, 14.0)
	for n in int(seconds * RATE):
		goes = lerpf(goes, pace, 0.12)
		x += goes / RATE
		var at := middle + Vector3(x, 0, 0)
		at.y = game.world.height(at.x, at.z)
		animal.pose(1.0 / RATE, at, -PI / 2, "walk" if pace > 0.0 else "graze")
		await _shoot(lens, animal, at + Vector3(0.6, 0.8, 4.6 * _side) * tall * (1.0 if pace < 5.0 else 1.3), "%s_%04d" % [kind, number])
		number += 1
	return number


## Films an action of a bear, or a mood such as "graze", "rest" or "dead" of any animal.
func _film_act(animal: Node3D, kind: String, act: String, middle: Vector3, lens: Camera3D, number: int) -> int:
	var tall: float = animal.scale.y
	var known: Dictionary = Bear.ACTS.merged(Beasts.ACTS)
	var acts: bool = animal is Bear and known.has(act)
	var seconds: float = known[act].time + 1.2 if acts else 5.0
	if acts:
		animal.perform(act)
	for n in int(seconds * RATE):
		if acts and n == int(2.2 * RATE):
			animal.release()
		var mood := "eat" if act == "eat" else "attack" if act in ["roar", "swipe", "slam"] else "alert" if acts else act
		animal.pose(1.0 / RATE, middle, -PI / 2, mood)
		await _shoot(lens, animal, middle + Vector3(2.4, 0.9, 4.2 * _side) * tall * (1.35 if act in ["stand", "slam"] else 1.0), "%s_%04d" % [kind, number])
		number += 1
	return number
