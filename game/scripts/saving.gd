## Writes the game to a file and reads it back.
class_name Saving

## File of the saved game; empty for the one of the world played.
static var path := ""
static var _kept := false


static func file_of(game: Node) -> String:
	return path if path != "" else "user://save-%s.json" % game.world.mark()


## Writes the game and tells whether it could. The save found by this run is kept as `.old`;
## a copy written to the file `copy` leaves the saved game alone.
static func write(game: Node, copy := "") -> bool:
	var player: Player = game.player
	var crafting: Crafting = game.crafting
	var state := {
		world = str(game.world.mark()), hours = game.sky.hours, place = _three(player.position), yaw = player.yaw, who = player.body.who,
		aboard = crafting.boats.find(player.boat), bag = player.bag, health = player.health, food = player.food, warmth = player.warmth,
		taken = game.gathering.taken.keys(), felled = Array(game.woods.felled), home = _three(crafting.home),
		explored = Marshalls.raw_to_base64(game.hud.explored.get_data()),
		trunks = game.woods.timber().map(func(t: Dictionary) -> Dictionary:
			return {species = t.species, diameter = t.diameter, height = t.height, foot = _three(t.foot), way = _three(t.way), volume = t.volume}),
		boats = crafting.boats.map(func(b: Boat) -> Dictionary:
			return {kind = b.kind, species = b.species, at = _three(b.global_position), yaw = b.global_rotation.y,
				fits = b.fits.keys(), hull = b.hull, tear = b.tear, stone = b.stone, anchor = null if b.anchor == null else _three(b.anchor)}),
		places = crafting.places.map(func(p: Dictionary) -> Dictionary:
			return {kind = p.kind, at = _three(p.node.global_position), yaw = p.yaw, fuel = p.get("fuel", 0.0), store = p.get("store", {}), wet = p.wet, wear = p.get("wear", 0.0)}),
		houses = crafting.building.written(), tool = player.tool, lesson = game.tutorial.step, killed = game.herds.killed, bears = game.bears.killed, said = game.thoughts.said, waiting = game.thoughts.waiting,
		stations = game.stations.written(), known = player.known.keys(), heat = player.heat,
		fallen = game.fallen.written(), heart = player.heart, cave = game.landscape.cave.written(), wounds = player.fighting.wounds,
	}
	var to := copy if copy != "" else file_of(game)
	var file := FileAccess.open(to + ".new", FileAccess.WRITE)
	if file == null or not file.store_string(JSON.stringify(state)):
		push_error("cannot write %s" % to)
		return false
	file.close()
	if copy == "":
		if not _kept and FileAccess.file_exists(to):
			DirAccess.rename_absolute(to, to + ".old")
		_kept = true
	return DirAccess.rename_absolute(to + ".new", to) == OK


## Writes the game, then moves it to `.before`, where only the next restart replaces it.
static func set_aside(game: Node) -> bool:
	return write(game) and DirAccess.rename_absolute(file_of(game), file_of(game) + ".before") == OK


## Restores the saved game, or the `copy` of one; false when there is none for this world.
static func read(game: Node, copy := "") -> bool:
	var from := copy if copy != "" else file_of(game)
	if not FileAccess.file_exists(from):
		return false
	var state: Variant = JSON.parse_string(FileAccess.get_file_as_string(from))
	if not state is Dictionary or state.get("world", "") != game.world.mark():
		return false
	var player: Player = game.player
	game.sky.hours = state.hours
	player.position = _vector(state.place)
	player.yaw = state.yaw
	if state.get("who", "") in Character.PEOPLE:
		player.become(state.who)
	player.health = state.health
	player.food = state.food
	player.warmth = state.warmth
	for key: String in state.bag:
		player.gain(key, int(state.bag[key]))
	for cell: String in state.taken:
		game.gathering.restore(cell)
	for id: float in state.felled:
		game.landscape.forest.fell(int(id))
		game.woods.felled.append(int(id))
	for t: Dictionary in state.trunks:
		game.woods.lay(int(t.species), t.diameter, t.height, _vector(t.foot), _vector(t.way))
		game.woods.trunks[-1].volume = t.volume
	for b: Dictionary in state.boats:
		var boat: Boat = game.crafting.launch(b.kind, int(b.species), _vector(b.at), b.yaw)
		for what: String in b.get("fits", []):
			Fitting.fit(boat, what)
		boat.hull = b.get("hull", 0.0)
		boat.tear = b.get("tear", 0.0)
		boat.stone = b.get("stone", false)
		if b.get("anchor") != null:
			boat.drop(_vector(b.anchor))
	for p: Dictionary in state.places:
		if Furniture.ALL.has(p.kind):
			game.crafting.put(p.kind, _vector(p.at), p.yaw, {fuel = p.fuel, store = p.store, wet = p.get("wet", 0.0), wear = p.get("wear", 0.0)} if p.has("fuel") else {})
	game.crafting.building.restore(state.get("houses", []))
	player.tool = state.get("tool", "axe")
	game.stations.restore(state.get("stations", {}))
	for key: String in state.get("known", []):
		player.known[key] = true
	player.heat = state.get("heat", 0.0)
	game.storm.forget()
	game.fallen.restore(state.get("fallen", []))
	player.heart = state.get("heart", 0.0)
	player.fighting.wounds = state.get("wounds", 0.0)
	game.tutorial.step = int(state.get("lesson", -1))
	game.herds.killed = state.get("killed", {})
	game.bears.killed = state.get("bears", {})
	game.landscape.cave.restore(state.get("cave", {}))
	# A game from before the voice has its waking behind it.
	game.thoughts.said.assign(state.get("said", Thoughts.WAKING))
	game.thoughts.waiting.assign(state.get("waiting", []))
	game.crafting.home = _vector(state.home)
	if int(state.aboard) >= 0:
		player.board(game.crafting.boats[int(state.aboard)])
	game.hud.explored.set_data(256, 128, false, Image.FORMAT_L8, Marshalls.base64_to_raw(state.explored))
	return true


static func _three(v: Vector3) -> Array:
	var at := Crossing.true_place(v)
	return [at.x, at.y, at.z]


static func _vector(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])
