## What can be carried and made.
##
## `needs` items, `timber` cubic meters of felled trunks lying near, `trunk` the smallest
## diameter of a single trunk, `floats` the heaviest green wood in kg/m³. `place` puts a thing in
## the world instead of the bag; those of the land are built from the build menu. `any` takes one
## item of a sort, and `by` a workshop close by.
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
	"bandage": {name = "Bandage", mass = 0.1},
	"berries": {name = "Berries", mass = 0.1, food = 7.0},
	"mussel": {name = "Mussels", mass = 0.2, food = 5.0},
	"cooked_mussel": {name = "Cooked mussels", mass = 0.15, food = 18.0},
	"coconut": {name = "Coconut", mass = 1.1, food = 14.0},
	"mushroom": {name = "Mushroom", mass = 0.08, food = 5.0},
	"rod": {name = "Fishing rod", mass = 0.6},
	"spear": {name = "Spear", mass = 1.2},
	"trout": {name = "Brown trout", mass = 0.5, sort = "fish"},
	"char": {name = "Arctic char", mass = 0.9, sort = "fish"},
	"grayling": {name = "Grayling", mass = 0.6, sort = "fish"},
	"salmon": {name = "Atlantic salmon", mass = 4.0, sort = "fish"},
	"barbel": {name = "Barbel", mass = 1.4, sort = "fish"},
	"mountain_mullet": {name = "Mountain mullet", mass = 0.3, sort = "fish"},
	"cod": {name = "Atlantic cod", mass = 3.5, sort = "fish"},
	"herring": {name = "Herring", mass = 0.25, sort = "fish"},
	"mackerel": {name = "Mackerel", mass = 0.45, sort = "fish"},
	"sea_bass": {name = "Sea bass", mass = 1.6, sort = "fish"},
	"sea_bream": {name = "Gilt-head bream", mass = 0.9, sort = "fish"},
	"sardine": {name = "Sardine", mass = 0.09, sort = "fish"},
	"bonito": {name = "Bonito", mass = 2.8, sort = "fish"},
	"snapper": {name = "Yellowtail snapper", mass = 1.1, sort = "fish"},
	"parrotfish": {name = "Stoplight parrotfish", mass = 1.5, sort = "fish"},
	"mahi_mahi": {name = "Mahi-mahi", mass = 7.0, sort = "fish"},
	"cooked_fish": {name = "Grilled fish", mass = 0.3, food = 20.0},
	"smoked_fish": {name = "Smoked fish", mass = 0.2, food = 24.0},
	"venison": {name = "Raw meat", mass = 0.5},
	"cooked_venison": {name = "Roast meat", mass = 0.4, food = 30.0},
	"smoked_venison": {name = "Smoked meat", mass = 0.25, food = 34.0},
	"hide": {name = "Hide", mass = 2.5},
	"leather": {name = "Leather", mass = 1.5},
	"bear_fat": {name = "Bear fat", mass = 0.5, food = 16.0},
	"great_claw": {name = "Great claw", mass = 0.3},
	"coat": {name = "Leather coat", mass = 2.6},
	"anchor": {name = "Anchor stone", mass = 6.0},
}

## Sorts of recipes, in the order of their tabs.
const GROUPS: Array[String] = ["Tools", "Materials", "Food", "Boats"]

## What a thing is good for or where it is found.
const ABOUT := {
	"stone": "Lies on beaches and slopes. For fires and hearths.",
	"flint": "Dark, sharp stones of the beach. For edges and points.",
	"stick": "Washed up on the beach, or under the trees.",
	"fibre": "Stalks of any tall grass, sedge or reed.",
	"rope": "Twisted stalks. Holds tools, frames and boats together.",
	"cloth": "For sails. A loom makes it of less fibre.",
	"axe": "Fells trees. Their trunks are what one builds with.",
	"torch": "Lights the way at night, for as long as it is carried.",
	"rod": "Look at the water and click to cast.",
	"spear": "Click to strike what is close with it, or to throw it at what is not.",
	"bandage": "Closes a good part of the wounds. 4 ties one on.",
	"bear_fat": "Heavy food for cold days.",
	"great_claw": "As long as a hand. Nobody will doubt the story.",
	"coat": "Keeps the cold out as long as it is dry.",
	"hide": "Of deer and bears. A tanning frame turns it into leather.",
	"leather": "Two make a coat, at a workbench.",
	"mussel": "Sit at the edge of the sea. Far better cooked.",
	"cooked_mussel": "Quick food for the first days.",
	"cooked_fish": "A big fish gives several portions.",
	"cooked_venison": "A spit over the fire gives one more portion.",
	"smoked_fish": "Fills more than grilled fish.",
	"smoked_venison": "The most filling food there is.",
	"anchor": "Aboard, C casts it: a boat that lies to it rides out a storm.",
	"raft": "Slow and steady. Its trunks must be of wood that floats green.",
	"dugout": "One thick trunk, hollowed out. Paddled, and narrow.",
	"karve": "The fastest under sail, and closest to the wind.",
}

const RECIPES := [
	{key = "rope", name = "Rope", group = "Materials", needs = {"fibre": 4}, makes = 1},
	{key = "cloth", name = "Woven cloth", group = "Materials", needs = {"fibre": 10}, makes = 1},
	{key = "axe", name = "Flint axe", group = "Tools", needs = {"stick": 1, "flint": 1, "rope": 1}, makes = 1},
	{key = "torch", name = "Torch", group = "Tools", needs = {"stick": 1, "fibre": 3}, makes = 1},
	{key = "cooked_mussel", name = "Cooked mussels", group = "Food", needs = {"mussel": 1}, makes = 1, fire = true},
	{key = "bandage", name = "Bandage", group = "Tools", needs = {"cloth": 1}, makes = 2},
	{key = "rod", name = "Fishing rod", group = "Tools", needs = {"stick": 2, "rope": 1}, makes = 1},
	{key = "spear", name = "Spear", group = "Tools", needs = {"stick": 2, "flint": 1, "rope": 1}, makes = 1},
	{key = "cooked_fish", name = "Grilled fish", group = "Food", needs = {}, any = "fish", makes = 1, fire = true},
	{key = "cooked_venison", name = "Roast meat", group = "Food", needs = {"venison": 1}, makes = 1, fire = true},
	{key = "smoked_fish", name = "Smoked fish", group = "Food", needs = {"stick": 1}, any = "fish", makes = 1, by = "smoking_rack"},
	{key = "smoked_venison", name = "Smoked meat", group = "Food", needs = {"venison": 1, "stick": 1}, makes = 1, by = "smoking_rack"},
	{key = "cloth", name = "Woven cloth, on a loom", group = "Materials", needs = {"fibre": 6}, makes = 1, by = "loom"},
	{key = "leather", name = "Leather", group = "Materials", needs = {"hide": 1}, makes = 1, by = "tanning_frame"},
	{key = "coat", name = "Leather coat", group = "Tools", needs = {"leather": 2, "rope": 1}, makes = 1, by = "workbench"},
	{key = "campfire", name = "Campfire", needs = {"stick": 8, "stone": 6}, place = "land"},
	{key = "shelter", name = "Lean-to shelter", needs = {"stick": 14, "rope": 3, "fibre": 10}, place = "land"},
	{key = "anchor", name = "Anchor stone", group = "Boats", needs = {"stone": 6, "rope": 3}, makes = 1},
	{key = "raft", name = "Raft", group = "Boats", needs = {"rope": 8, "cloth": 3}, timber = 2.2, floats = 940.0, place = "water"},
	{key = "dugout", name = "Dugout canoe", group = "Boats", needs = {"stone": 4}, timber = 1.2, trunk = 0.55, place = "water"},
	{key = "karve", name = "Sailing boat", group = "Boats", needs = {"rope": 14, "cloth": 12}, timber = 5.0, place = "water"},
]


static func describe(recipe: Dictionary) -> String:
	var parts: Array[String] = []
	if recipe.has("any"):
		parts.append("1 " + recipe.any)
	for key: String in recipe.needs:
		parts.append("%d %s" % [recipe.needs[key], ALL[key].name.to_lower()])
	if recipe.has("trunk"):
		parts.append("one trunk at least %d cm thick" % int(recipe.trunk * 100))
	elif recipe.has("timber"):
		parts.append(("%.1f" if recipe.timber > 0.9 else "%.2f") % recipe.timber + " m³ of trunks nearby")
	if recipe.has("by"):
		parts.append("a " + Furniture.ALL[recipe.by].name.to_lower())
	if recipe.has("fire"):
		parts.append("a fire")
	if recipe.get("place", "") == "water":
		parts.append("shallow water")
	return ", ".join(parts)
