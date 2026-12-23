## What can be carried and made.
class_name Items

## Name, mass in kilograms, food value.
const ALL := {
	"stone": {name = "Stone", mass = 0.9},
	"flint": {name = "Flint", mass = 0.4},
	"stick": {name = "Stick", mass = 0.35},
	"fibre": {name = "Plant fibre", mass = 0.08},
	"rope": {name = "Rope", mass = 0.4},
	"cloth": {name = "Woven cloth", mass = 0.6},
	"axe": {name = "Flint axe", mass = 1.4},
	"torch": {name = "Torch", mass = 0.7},
	"berries": {name = "Berries", mass = 0.1, food = 7.0},
	"mussel": {name = "Mussels", mass = 0.2, food = 5.0},
	"cooked_mussel": {name = "Cooked mussels", mass = 0.15, food = 18.0},
	"coconut": {name = "Coconut", mass = 1.1, food = 14.0},
	"mushroom": {name = "Mushroom", mass = 0.08, food = 5.0},
}

## `needs` items, `timber` cubic meters of felled trunks lying near, `trunk` the smallest
## diameter of a single trunk, `floats` the heaviest green wood in kg/m³. `place` puts a thing in the world instead of the bag.
const RECIPES := [
	{key = "rope", name = "Rope", needs = {"fibre": 4}, makes = 1},
	{key = "cloth", name = "Woven cloth", needs = {"fibre": 10}, makes = 1},
	{key = "axe", name = "Flint axe", needs = {"stick": 1, "flint": 1, "rope": 1}, makes = 1},
	{key = "torch", name = "Torch", needs = {"stick": 1, "fibre": 3}, makes = 1},
	{key = "cooked_mussel", name = "Cooked mussels", needs = {"mussel": 1}, makes = 1, fire = true},
	{key = "campfire", name = "Campfire", needs = {"stick": 8, "stone": 6}, place = "land"},
	{key = "shelter", name = "Lean-to shelter", needs = {"stick": 14, "rope": 3, "fibre": 10}, place = "land"},
	{key = "raft", name = "Raft", needs = {"rope": 8, "cloth": 3}, timber = 2.2, floats = 940.0, place = "water"},
	{key = "dugout", name = "Dugout canoe", needs = {"stone": 4}, timber = 1.2, trunk = 0.55, place = "water"},
	{key = "karve", name = "Sailing boat", needs = {"rope": 14, "cloth": 12}, timber = 5.0, place = "water"},
]


static func describe(recipe: Dictionary) -> String:
	var parts: Array[String] = []
	for key: String in recipe.needs:
		parts.append("%d %s" % [recipe.needs[key], ALL[key].name.to_lower()])
	if recipe.has("trunk"):
		parts.append("one trunk at least %d cm thick" % int(recipe.trunk * 100))
	elif recipe.has("timber"):
		parts.append("%.1f m³ of trunks nearby" % recipe.timber)
	if recipe.has("fire"):
		parts.append("a fire")
	if recipe.get("place", "") == "water":
		parts.append("shallow water")
	return ", ".join(parts)
