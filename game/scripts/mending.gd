## Mending with a few strokes: pieces of a building, the lean-to, the hull and the sail of a boat.
class_name Mending

## What a stroke on a hull or a sail takes, and the harm that it undoes.
const HULL := {"stick": 3, "rope": 1}
const HULL_STROKE := 0.25
const SAIL := {"cloth": 1}
const SAIL_STROKE := 0.5
## Less than this is not worth a stroke.
const LEAST := 0.04


## What the mending key would do here: a text, and an action when the bag holds what it takes.
static func offer(player: Player) -> Dictionary:
	var crafting := player.crafting
	var boat := player.boat if player.boat else crafting.boat_near(player.position)
	if boat and boat.tear > LEAST:
		return _stroke(player, "the sail", boat.tear, SAIL, func() -> void: boat.tear = maxf(boat.tear - SAIL_STROKE, 0.0))
	if boat and boat.hull > LEAST:
		return _stroke(player, "the hull", boat.hull, HULL, func() -> void: boat.hull = maxf(boat.hull - HULL_STROKE, 0.0))
	if player.boat:
		return {}
	# At a fire where the action key cooks, this key feeds it.
	var fire := crafting.thing(player.sight(), player.ahead())
	if crafting.hungry(fire) and not crafting.to_cook().is_empty() and Furniture.ALL[fire.kind].get("cooks", false):
		return {text = "Add sticks, burns %d h more" % ceili(fire.fuel), act = crafting.feed.bind(fire)}
	var piece := crafting.building.aimed(player.sight(), player.ahead())
	if not piece.is_empty() and piece.wear > LEAST:
		return _stroke(player, "the " + Pieces.ALL[piece.kind].name.to_lower(), piece.wear, Wear.costs(piece.kind),
			func() -> void: crafting.building.set_wear(piece, maxf(piece.wear - Wear.STROKE, 0.0)))
	for p in crafting.places:
		if p.get("wear", 0.0) > LEAST and p.node.global_position.distance_to(player.position) < 3.0:
			return _stroke(player, "the lean-to", p.wear, Wear.costs("shelter"), func() -> void: crafting.set_wear(p, maxf(p.wear - Wear.STROKE, 0.0)))
	return {}


static func _stroke(player: Player, what: String, harm: float, needs: Dictionary, undo: Callable) -> Dictionary:
	var parts: Array[String] = []
	var short := false
	for key: String in needs:
		parts.append("%d %s" % [needs[key], Items.ALL[key].name.to_lower()])
		short = short or not player.has(key, needs[key])
	var out := {text = "Mend %s, %d %% damaged: %s" % [what, ceili(harm * 100.0), ", ".join(parts)]}
	if short:
		out.text += " (missing)"
		return out
	out.act = func() -> void:
		for key: String in needs:
			player.gain(key, -needs[key])
		undo.call()
		if player.boat == null and not player.swimming:
			player.body.act("chop")
		player.landscape.sounds.chop()
	return out
