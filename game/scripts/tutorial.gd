## The basics, one step at a time, from the first beach to the first morning. Off unless asked for.
class_name Tutorial
extends Node

## The step shown; -1 when the tutorial is off, as it is unless one asks for it.
var step := -1

var _game: Node
var _shown := -1
## What was so when the step began.
var _place := Vector3.ZERO
var _was := {}
var _steps: Array[Dictionary] = []
var _guarded := false


func setup(game: Node) -> void:
	_game = game
	var player: Player = game.player
	var crafting: Crafting = game.crafting
	var count := func(key: String, need: int) -> String: return "%s %d of %d" % [Items.ALL[key].name, mini(player.bag.get(key, 0), need), need]
	_steps = [
		{title = "Look around and walk", text = func() -> String: return "Turn with the mouse, walk with W A S D, run with Shift, jump with Space. V changes between the view from behind and that of the eyes.",
			done = func() -> bool: return player.position.distance_to(_place) > 12.0},
		{title = "Gather", text = func() -> String: return "Look at something on the ground and press E. Flint and sticks wash up on the beach; any tuft of tall grass gives fibre, from the top of the beach on.\n%s,  %s,  %s" % [count.call("stick", 1), count.call("flint", 1), count.call("fibre", 4)],
			done = func() -> bool: return player.has("axe") or (player.has("stick") and player.has("flint") and (player.has("fibre", 4) or player.has("rope")))},
		{title = "Make an axe", text = func() -> String: return "Open the bag with Tab. Click the rope on the right, then Make; then the axe, of the rope, the stick and the flint.",
			done = func() -> bool: return player.has("axe")},
		{title = "Fell a tree", text = func() -> String: return "Walk up to a tree and strike it with the left button until it falls. Thin trees take few blows. Stay out from under it: the trunk is what you build with.",
			done = func() -> bool: return game.woods.felled.size() > _was.felled},
		{title = "Eat", text = func() -> String: return "Food runs down slowly. Mussels sit at the water's edge, berries in the clearings, mushrooms under the trees. Pick some with E, then eat from the bag.",
			done = func() -> bool: return player.meals > _was.meals},
		{title = "Light a fire", text = func() -> String: return "Press B to build, 2 for the fires, and click where it should stand. The wheel changes what you build, R turns it.\n%s,  %s" % [count.call("stick", 8), count.call("stone", 6)],
			done = func() -> bool: return crafting.places.any(func(p: Dictionary) -> bool: return p.get("fuel", 0.0) > 0.0)},
		{title = "Guard yourself", text = func() -> String: return "Not everything here runs away. Take the axe with 1, hold the right button to raise it against a blow, and leap aside with Q. Wounds close with food, warmth and sleep, or with a bandage made of cloth.\n" + ("Now leap." if _guarded else "Raise the axe."),
			done = func() -> bool:
				_guarded = _guarded or player.fighting.guard
				return _guarded and player.fighting.dodging()},
		{title = "Catch a fish", text = func() -> String: return "Make a fishing rod of two sticks and a rope, and pick it with 2. Look at the water and click to cast. When the float goes under, click, then hold the button to reel in, and let go when the line strains.",
			done = func() -> bool: return game.angling.landed > _was.landed},
		{title = "Cook it", text = func() -> String: return "Look at the burning fire and press E: it cooks the fish, mussels or meat of your bag. G puts sticks on it meanwhile. Cooked food fills far better.",
			done = func() -> bool: return player.has("cooked_fish") or player.has("cooked_mussel") or player.has("cooked_venison") or player.meals > _was.meals},
		{title = "A roof before the night", text = func() -> String: return "The night is cold, and rain chills. The quickest shelter is the lean-to: press B, then 1, and turn the wheel back once.\n%s,  %s,  %s\nWith trunks close by you can build a house instead: a floor first, then walls, a door and a roof, and a straw bed in it." % [count.call("stick", 14), count.call("rope", 3), count.call("fibre", 10)],
			done = func() -> bool: return crafting.places.any(func(p: Dictionary) -> bool: return p.kind == "shelter" or p.kind == "bed" and crafting.building.cover(p.node.global_position).roof)},
		{title = "Before the storm", text = func() -> String: return "When the birds fall silent and a swell runs in, a storm is hours away. Sit it out under a roof with walls, off the water. What it damages is mended with G: look at the worn piece, with a stick or some fibre in the bag. Fires in the open go out. Press N when you have read this.",
			done = func() -> bool: return game.storm.force > 0.5 and crafting.cover(player.position).roof},
		{title = "The first night", text = func() -> String:
			if fposmod(game.sky.hours, 24.0) > 5.0 and fposmod(game.sky.hours, 24.0) < 17.0:
				return "Until dusk you can gather sticks for the fire: look at it and press E to feed it. T passes the time faster. From five in the afternoon, sleep in your shelter with E."
			return "Feed the fire with E so that it burns until morning, then step into your shelter and press E to sleep.",
			done = func() -> bool: return game.sky.hours > _was.night and fposmod(game.sky.hours, 24.0) > 5.0 and fposmod(game.sky.hours, 24.0) < 12.0},
	]


func start() -> void:
	step = 0
	_guarded = false
	_shown = -1


func stop() -> void:
	step = -1
	_shown = -1
	_game.hud.teach("", "")


func skip() -> void:
	if step >= 0:
		step += 1


func follow() -> void:
	if step < 0:
		return
	if step >= _steps.size():
		_game.hud.say("You know the basics. The islands are yours: build, fish, hunt, and take to the sea.")
		stop()
		return
	if _shown != step:
		_shown = step
		_place = _game.player.position
		# The night to sleep through ends on the next morning.
		_was = {felled = _game.woods.felled.size(), meals = _game.player.meals, landed = _game.angling.landed, night = ceilf((_game.sky.hours - 5.0) / 24.0) * 24.0}
	var now := _steps[step]
	if now.done.call():
		_game.landscape.sounds.pick()
		step += 1
		return
	_game.hud.teach("%d of %d — %s" % [step + 1, _steps.size(), now.title], now.text.call() + "\n[N] skip this step")
