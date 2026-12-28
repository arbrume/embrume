## Plucks grass for fibre and makes things on the screen of the bag, with the mouse and the keys.
##
## Run with `-- --new --script=res://checks/bag.gd`; `--pictures=FOLDER` keeps what it looks like.
extends "res://checks/play.gd"

var bag: Bag


func _init() -> void:
	called = "bag"
	parts = ["fibre", "screen", "keys", "wounds", "cooking"]


## The number of an item's recipe in `Items.RECIPES`.
func number(key: String) -> int:
	return Items.RECIPES.find_custom(func(r: Dictionary) -> bool: return r.key == key)


## Clicks the middle of a control, or of the slot of a thing in a grid once it is laid out.
func click(on: Control, key := "", double := false) -> void:
	await wait(0.1)
	if key != "":
		on = slot(on, key)
	var at := get_window().get_final_transform() * on.get_global_transform_with_canvas() * (on.size * 0.5)
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.double_click = double and down
		event.position = at
		event.global_position = at
		Input.parse_input_event(event)
		await wait(0.05)


func slot(grid: GridContainer, key: String) -> Button:
	return grid.get_children().filter(func(b: Button) -> bool: return b.get_meta("key") == key)[0]


## From where a game starts, fibre has to be found within a short walk.
func fibre() -> void:
	var player: Player = game.player
	var home: Vector3 = game.crafting.home
	var close: Array = game.landscape.forest.tufts(home, 60.0)
	check(close.size() >= 20, "%d tufts of grass within 60 m of the start" % close.size())
	close.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.at.distance_to(home) < b.at.distance_to(home))
	print("      the closest is %.0f m away" % close[0].at.distance_to(home))
	var got := 0
	var tried := 0
	for t: Dictionary in close:
		if tried == 8:
			break
		stand(t.at + Vector3(0.9, 0, 0.6))
		look_at_point(t.at + Vector3(0, t.height * 0.35, 0))
		await wait(0.1)
		if got == 0:
			await picture("tuft")
		var offer := player.offer()
		# A stone beside the tuft goes before it.
		if offer.get("text", "").begins_with("Take"):
			continue
		tried += 1
		if offer.has("act") and offer.text.begins_with("Pluck"):
			offer.act.call()
			got += 1
		else:
			print("      not plucked at %s: %s" % [t.at, offer.get("text", "nothing in reach")])
	check(got >= 7 and player.bag.get("fibre", 0) >= got, "plucked %d of 8 tufts: %s" % [got, player.bag])
	check(game.landscape.forest.tufts(home, 60.0).size() == close.size() - got, "what is plucked is gone")
	var file := OS.get_user_data_dir() + "/bag-check.json"
	Saving.write(game, file)
	check("g%d,%d" % [close[0].cell.x, close[0].cell.y] in JSON.parse_string(FileAccess.get_file_as_string(file)).taken, "and is written in the saved game")
	DirAccess.remove_absolute(file)


func screen() -> void:
	var player: Player = game.player
	bag = game.hud.bag
	player.bag.clear()
	for item: Array in [["stick", 9], ["flint", 3], ["fibre", 14], ["stone", 5], ["berries", 6], ["trout", 2], ["hide", 1]]:
		player.gain(item[0], item[1])
	game.hud.open_bag(true)
	await wait(0.2)
	check(game.crafting.can_make(Items.RECIPES[bag.recipe]) == "", "opens on something one can make: %s" % Items.RECIPES[bag.recipe].name)
	for key: String in Items.ALL:
		if not ResourceLoader.exists("res://icons/%s.png" % key):
			check(false, "%s has no icon" % key)
	await click(bag._side_grid, "rope")
	check(bag.recipe == number("rope"), "a click picks a recipe")
	await picture("bag_rope")
	bag._count(2)
	bag.make()
	check(player.bag.rope == 3 and player.bag.fibre == 2, "made three ropes at once: %s" % player.bag)
	player.gain("fibre", 12)
	bag._count(2)
	await click(bag._side_grid, "rope")
	check(bag.recipe == number("rope") and bag.times == 3, "a click on the recipe picked keeps the count")
	await click(bag._side_grid, "rope", true)
	check(player.bag.rope == 4 and player.bag.fibre == 10, "a double click makes one, whatever the count: %s" % player.bag)
	player.gain("rope", -1)
	player.gain("fibre", -8)
	bag._count(50)
	check(bag.times == 1, "no more at once than there is stuff for")
	await click(bag._side_grid, "axe", true)
	check(player.has("axe") and player.bag.rope == 2, "a double click makes an axe")
	bag.choose(number("spear"))
	bag.make()
	check(player.has("spear"), "made a spear")
	await click(bag._bag_grid, "spear")
	check(bag.picked == "spear", "a click looks at a thing of the bag")
	bag.use("spear")
	check(player.held() == "spear", "the spear is taken in the hand")
	player.food = 40.0
	await click(bag._bag_grid, "berries", true)
	check(player.food > 45.0 and player.bag.berries == 5, "a double click eats")
	bag.choose(number("coat"))
	await picture("bag_coat")
	bag.choose(number("raft"))
	await picture("bag_raft")
	bag.choose(number("cooked_fish"))
	check(game.crafting.most(Items.RECIPES[bag.recipe]) == 0, "no grilled fish without a fire")
	game.crafting.put("campfire", player.position + Vector3(1.5, 0, 0), 0.0)
	await wait(0.6)
	check(bag._detail.get_child(-2).disabled == false, "the screen sees a fire that was lit")
	bag._group = "Food"
	bag.fill()
	await picture("bag_food")
	bag._group = "All"
	var store: Dictionary = game.crafting.put("basket", player.position + Vector3(-1.5, 0, 0), 0.0)
	game.hud.open_store(store)
	await wait(0.1)
	await click(bag._bag_grid, "stone")
	check(store.store.get("stone", 0) == 5 and not player.has("stone"), "stones into the basket")
	bag.move("stone", -2)
	check(store.store.stone == 3 and player.bag.stone == 2, "two of them back")
	await picture("bag_store")


## The keys still reach the game after a click on the screen.
func keys() -> void:
	game.hud.open_bag(true)
	await click(game.hud.bag._side_grid, "rope")
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_TAB
		event.physical_keycode = KEY_TAB
		event.pressed = down
		Input.parse_input_event(event)
		await wait(0.1)
	check(not game.hud.bag_open and not game.hud.bag.visible, "Tab closes the bag after a click in it")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## The remedy picked is the one used; the key 4 takes the bandages first.
func wounds() -> void:
	var player: Player = game.player
	player.bag.clear()
	player.gain("bandage", 2)
	player.gain("salve", 2)
	player.fighting.rest(1.0)
	player.fighting.wounds = 70.0
	game.hud.bag.use("salve")
	check(player.bag.bandage == 2 and player.bag.salve == 1 and player.fighting.wounds < 1.0, "salve picked in the bag: left %s" % player.bag)
	player.fighting.wounds = 70.0
	game.hud.bag.use("bandage")
	check(player.bag.bandage == 1 and player.bag.salve == 1, "a bandage picked: left %s" % player.bag)
	player.fighting.wounds = 70.0
	player.fighting.bandage()
	check(not player.has("bandage") and player.bag.salve == 1, "the key takes the last bandage: left %s" % player.bag)
	player.fighting.bandage()
	check(not player.has("salve"), "then the salve")


## The action key cooks at a fire, the mending key feeds it, and a workbench offers no cooking.
func cooking() -> void:
	var player: Player = game.player
	var crafting: Crafting = game.crafting
	bag = game.hud.bag
	var at := clearing(6.0)
	stand(at)
	crafting.put("spit", at + Vector3(0, 0, -1.8), 0.0)
	var fire: Dictionary = crafting.places[-1]
	fire.fuel = 5.0
	player.bag.clear()
	for item: Array in [["trout", 2], ["venison", 1], ["stick", 4]]:
		player.gain(item[0], item[1])
	look_at_point(fire.node.global_position + Vector3(0, 0.5, 0))
	await wait(0.2)
	var offer := player.offer()
	check(offer.get("text", "").begins_with("Grill the fish"), "a fire offers to grill: %s" % offer.get("text", ""))
	check(Mending.offer(player).get("text", "").begins_with("Add sticks"), "and the other key feeds it")
	offer.act.call()
	check(player.has("cooked_fish", 2) and not player.has("trout"), "both fish are grilled: %s" % player.bag)
	offer = player.offer()
	check(offer.get("text", "").begins_with("Roast"), "then it roasts the meat: %s" % offer.get("text", ""))
	offer.act.call()
	check(player.has("cooked_venison"), "the meat is roasted")
	check("add sticks" in player.offer().get("text", ""), "with nothing left to cook, the action key feeds the fire")
	player.gain("trout", 1)
	game.hud.open_store({work = "workbench"})
	await wait(0.2)
	var shown := bag._side_grid.get_children().map(func(b: Button) -> String: return b.get_meta("key"))
	check("coat" in shown and not "cooked_fish" in shown and not "raft" in shown, "the workbench shows its own work: %s" % [shown])
	await picture("workbench")
	game.hud.open_store({work = "great_loom"})
	await wait(0.2)
	check(bag._side_grid.get_child_count() == 0 and bag._detail.get_child_count() == 1, "a loom of which one knows nothing says so, and offers nothing else")
	await picture("great_loom")
	game.hud.open_bag(true)
	var coat: Dictionary = Items.RECIPES[number("coat")]
	for key: String in coat.needs:
		player.gain(key, coat.needs[key])
	bag.choose(number("coat"))
	var told := bag._detail.get_children().filter(func(l: Node) -> bool: return l is Label and "press B, then 4" in l.text)
	check(told.size() == 1 and crafting.can_make(coat) == "needs a workbench nearby", "the bag alone tells the keys that build a workbench: %s" % crafting.can_make(coat))
	game.hud.open_bag(false)
