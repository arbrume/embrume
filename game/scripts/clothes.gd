## What the castaway wears, and how heat and ice feel in it. Nobody has to change clothes: the best of
## the bag for the weather is worn.
class_name Clothes

## Degrees that a dry coat is worth, and what light clothes take off the heat.
const COATS := {"bear_coat": 12.0, "coat": 5.0}
const LIGHT := 6.0
const LAMP := 6.0
## Heat felt, in degrees, from which the body gets hotter, and below which it cools.
const HOT := 31.0
const MILD := 28.0


## Degrees that coat and lamp add in the cold.
static func warmth(player: Player) -> float:
	var out := LAMP if player.has("lamp") else 0.0
	for coat: String in COATS:
		if player.has(coat):
			# Water runs off the fur of a bear.
			return out + COATS[coat] * (1.0 - (0.35 if coat == "bear_coat" else 0.7) * player.soaked)
	return out


## Heat felt, in degrees: the sun and fires add to the air, shade, wind and wet clothes take from it.
static func heat(air: float, sun: float, shade: float, wind: float, soaked: float, fire: float, light: bool) -> float:
	return air + 7.0 * sun * (1.0 - shade) - 0.5 * minf(wind, 8.0) - 7.0 * soaked + 14.0 * fire - (LIGHT if light else 0.0)


## Change of the heat of the body in a second of play, in points of 100.
static func gain(felt: float, working: bool) -> float:
	if felt > HOT:
		return minf((felt - HOT) * 0.13 * (1.6 if working else 1.0), 1.4)
	return -clampf((HOT - felt) * 0.35, 0.15, 3.0) if felt < MILD else -0.1


## Share of the pace on ice: slippery without claws under the boots.
static func grip(player: Player, on_ice: bool) -> float:
	return 0.5 if on_ice and not player.has("crampons") else 1.0


## Heats or cools the castaway, who is hurt once the heat is full.
static func swelter(player: Player, delta: float, pace: float, roof: bool, fire: float) -> void:
	var here: Dictionary = player.sky.here
	var at := player.position
	var air: float = here.temperature - EmbrumeWorld.lapse() * maxf(at.y, 0.0)
	var shade := 1.0 if roof else 1.0 - player.landscape.world.ground(at.x, at.z).z if at.y > 0.5 and player.boat == null else 0.0
	var sun: float = player.sky.day_light() * (1.0 - 0.8 * here.cover)
	var felt := heat(air, sun, shade, player.sky.wind.length(), player.soaked, fire, player.has("light_clothes"))
	if player.swimming:
		felt = minf(felt, 15.0)
	var was := player.heat
	player.heat = clampf(player.heat + gain(felt, player.working()) * pace, 0.0, 100.0)
	if was < 50.0 and player.heat >= 50.0:
		player.said.emit("The heat is getting to you: find shade or water." + ("" if player.has("light_clothes") else " Light clothes would help."))
	if player.heat > 50.0:
		player.stamina -= delta * 13.0 * (player.heat - 50.0) / 50.0
	if player.heat >= 100.0:
		player.ail(pace * 0.4, "the heat")
