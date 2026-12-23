## Writes the game to a file and reads it back.
class_name Saving

static var path := "user://save.json"


static func write(game: Node) -> void:
	var player: Player = game.player
	var crafting: Crafting = game.crafting
	var state := {
		seed = game.world.seed(), hours = game.sky.hours, place = _three(player.position), yaw = player.yaw,
		aboard = crafting.boats.find(player.boat), bag = player.bag, health = player.health, food = player.food, warmth = player.warmth,
		taken = game.gathering.taken.keys(), felled = Array(game.woods.felled), home = _three(crafting.home),
		explored = Marshalls.raw_to_base64(game.hud.explored.get_data()),
		trunks = game.woods.trunks.map(func(t: Dictionary) -> Dictionary:
			return {species = t.species, diameter = t.diameter, height = t.height, foot = _three(t.foot), way = _three(t.way), volume = t.volume}),
		boats = crafting.boats.map(func(b: Boat) -> Dictionary:
			return {kind = b.kind, species = b.species, at = _three(b.global_position), yaw = b.global_rotation.y}),
		places = crafting.places.map(func(p: Dictionary) -> Dictionary:
			return {kind = p.kind, at = _three(p.node.global_position), yaw = p.yaw}),
	}
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("cannot write %s" % path)
		return
	file.store_string(JSON.stringify(state))


## Restores the saved game; false when there is none for this world.
static func read(game: Node) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var state: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not state is Dictionary or int(state.get("seed", -1)) != game.world.seed():
		return false
	var player: Player = game.player
	game.sky.hours = state.hours
	player.position = _vector(state.place)
	player.yaw = state.yaw
	player.health = state.health
	player.food = state.food
	player.warmth = state.warmth
	for key: String in state.bag:
		player.gain(key, int(state.bag[key]))
	for cell: String in state.taken:
		game.gathering.taken[cell] = true
	for id: float in state.felled:
		game.landscape.forest.fell(int(id))
		game.woods.felled.append(int(id))
	for t: Dictionary in state.trunks:
		game.woods.lay(int(t.species), t.diameter, t.height, _vector(t.foot), _vector(t.way))
		game.woods.trunks[-1].volume = t.volume
	for b: Dictionary in state.boats:
		game.crafting.launch(b.kind, int(b.species), _vector(b.at), b.yaw)
	for p: Dictionary in state.places:
		game.crafting.put(p.kind, _vector(p.at), p.yaw)
	game.crafting.home = _vector(state.home)
	if int(state.aboard) >= 0:
		player.board(game.crafting.boats[int(state.aboard)])
	game.hud.explored.set_data(128, 128, false, Image.FORMAT_L8, Marshalls.base64_to_raw(state.explored))
	return true


static func _three(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


static func _vector(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])
