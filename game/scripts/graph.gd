## The graph of everything that can be found and made, from the first beach to the ice: things,
## recipes, stations, and where each raw thing comes from. `checks/graph.gd` proves that it holds.
class_name Graph

## The islands in the order in which one can live on them: the name of its `site` in
## `world.json`, about where it lies, and the things without which one does not get there or gets
## nothing out of it.
const LANDS: Array[Dictionary] = [
	{key = "home", site = "first", about = Vector2(-1200, -4800), needs = []},
	{key = "north", site = "boreal", about = Vector2(6200, -6300), needs = ["karve", "coat"]},
	{key = "dry", site = "dry", about = Vector2(-8200, -2850), needs = ["tar_hull", "crucible"]},
	{key = "tropics", site = "tropics", about = Vector2(5600, 150), needs = ["bronze_axe", "light_clothes"]},
	{key = "south", site = "south", about = Vector2(8300, 4850), needs = ["sailcloth"]},
	{key = "ice", site = "ice", about = Vector2(-5600, 6350), needs = ["storm_sail", "bear_coat"]},
]

## Name, mass in kilograms, food value, sort. `use` is what a thing does by itself, for whoever has it.
const THINGS := {
	"stone": {name = "Stone", mass = 0.9,
		about = "Lies on beaches and slopes. For fires and hearths."},
	"flint": {name = "Flint", mass = 0.4,
		about = "Dark, sharp stones of the beach. For edges and points."},
	"stick": {name = "Stick", mass = 0.35,
		about = "Washed up on the beach, or under the trees."},
	"fibre": {name = "Plant fibre", mass = 0.08,
		about = "Stalks of any tall grass, sedge or reed."},
	"rope": {name = "Rope", mass = 0.4,
		about = "Twisted stalks. Holds tools, frames and boats together."},
	"cloth": {name = "Woven cloth", mass = 0.6,
		about = "For sails. A loom makes it of less fibre."},
	"axe": {name = "Flint axe", mass = 1.4, use = "strike",
		about = "Fells trees. Their trunks are what one builds with."},
	"torch": {name = "Torch", mass = 0.7, use = "light",
		about = "Lights the way at night, for as long as it is carried."},
	"bandage": {name = "Bandage", mass = 0.1, use = "heal",
		about = "Closes a good part of the wounds. 4 ties one on."},
	"berries": {name = "Berries", mass = 0.1, food = 7.0},
	"mussel": {name = "Mussels", mass = 0.2, food = 5.0,
		about = "Sit at the edge of the sea. Far better cooked."},
	"cooked_mussel": {name = "Cooked mussels", mass = 0.15, food = 18.0,
		about = "Quick food for the first days."},
	"coconut": {name = "Coconut", mass = 1.1, food = 14.0},
	"mushroom": {name = "Mushroom", mass = 0.08, food = 5.0},
	"rod": {name = "Fishing rod", mass = 0.6, use = "fish",
		about = "Look at the water and click to cast."},
	"spear": {name = "Spear", mass = 1.2, use = "strike",
		about = "Click to strike what is close with it, or to throw it at what is not."},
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
	"cooked_fish": {name = "Grilled fish", mass = 0.3, food = 20.0,
		about = "A big fish gives several portions."},
	"smoked_fish": {name = "Smoked fish", mass = 0.2, food = 24.0,
		about = "Fills more than grilled fish."},
	"venison": {name = "Raw meat", mass = 0.5},
	"cooked_venison": {name = "Roast meat", mass = 0.4, food = 30.0,
		about = "A spit over the fire gives one more portion."},
	"smoked_venison": {name = "Smoked meat", mass = 0.25, food = 34.0,
		about = "The most filling food there is."},
	"hide": {name = "Hide", mass = 2.5,
		about = "Of deer. A tanning frame turns it into leather."},
	"leather": {name = "Leather", mass = 1.5,
		about = "Two make a coat, at a workbench."},
	"coat": {name = "Leather coat", mass = 2.6, use = "warm",
		about = "Keeps the cold out as long as it is dry."},
	"anchor": {name = "Anchor stone", mass = 6.0, use = "moor",
		about = "Aboard, C casts it: a boat that lies to it rides out a storm."},
	# Later things.
	"pick": {name = "Stone pick", mass = 1.6, use = "dig",
		about = "Breaks ore out of the rock. It works from the bag."},
	"clay": {name = "Clay", mass = 0.8,
		about = "Grey lumps in the wet ground beside streams."},
	"bear_hide": {name = "Bear hide", mass = 4.0,
		about = "Heavy, and thick with fur. Two make a coat for the worst cold."},
	"fat": {name = "Fat", mass = 0.4,
		about = "Of bears. The base of a salve."},
	"great_claw": {name = "Great claw", mass = 0.3,
		about = "As long as a hand. Under a boot it would bite into ice."},
	"pine_root": {name = "Pine root", mass = 0.7,
		about = "Old roots of northern pines, red with resin. A kiln sweats tar out of them."},
	"tar": {name = "Tar", mass = 0.5,
		about = "Keeps water out of wood, and dirt out of wounds."},
	"charcoal": {name = "Charcoal", mass = 0.15,
		about = "Burns far hotter than wood: the one fuel that melts ore."},
	"crucible": {name = "Crucible", mass = 0.6,
		about = "A pot of burnt clay that holds molten metal, once."},
	"copper_ore": {name = "Copper ore", mass = 1.4,
		about = "Green stains on the rocks of dry slopes. A pick breaks it out."},
	"tin_ore": {name = "Tin ore", mass = 1.5,
		about = "Heavy black grains in pale rock, in dry country. A pick breaks it out."},
	"copper": {name = "Copper", mass = 1.0,
		about = "Soft, and good for a pot."},
	"bronze": {name = "Bronze", mass = 1.0,
		about = "Copper hardened with tin. It takes an edge and keeps it."},
	"cotton": {name = "Cotton", mass = 0.05,
		about = "White tufts on low bushes of the grassland."},
	"abaca": {name = "Abaca", mass = 0.3,
		about = "Stalks as tall as a house, of the strongest fibre. Only a bronze axe cuts them well."},
	"sailcloth": {name = "Sailcloth", mass = 0.9,
		about = "Too wide and too dense for a loom of sticks."},
	"bark": {name = "Bitter bark", mass = 0.1,
		about = "From shrubs of the rainforest. Boiled, it drives off heat and fatigue."},
	"dyewood": {name = "Dyewood", mass = 0.6,
		about = "Blood red inside. Boiled long enough, it gives its colour away."},
	"dye": {name = "Red dye", mass = 0.3,
		about = "For what should be seen from afar."},
	"resin": {name = "Resin", mass = 0.3,
		about = "Bleeds from the trunks of the southern woods. Cooked into cloth, it keeps the wet out."},
	"amber": {name = "Amber", mass = 0.05,
		about = "Washed up on southern beaches. Clear as glass, and warm to the hand."},
	"proofed": {name = "Proofed cloth", mass = 1.1,
		about = "Sailcloth cooked in resin. Neither rain nor wind goes through it."},
	"whale_bone": {name = "Whale bone", mass = 1.2,
		about = "From old skeletons on the shores of the ice, still full of oil."},
	"salve": {name = "Salve", mass = 0.1, use = "heal",
		about = "Tar and fat. Closes nearly every wound, and some health comes back. 4 puts it on after the bandages."},
	"draught": {name = "Bitter draught", mass = 0.4, use = "drink",
		about = "Cools at once, and for four minutes one feels neither cold nor fatigue as much."},
	"pot": {name = "Copper pot", mass = 1.8, use = "cook",
		about = "Over any fire, it turns meat and mushrooms into a stew. It works from the bag."},
	"stew": {name = "Stew", mass = 0.6, food = 55.0,
		about = "A whole meal, and it warms from the inside."},
	"bronze_axe": {name = "Bronze axe", mass = 1.7, use = "strike",
		about = "Fells a tree in half the blows, and strikes harder."},
	"bronze_spear": {name = "Bronze spear", mass = 1.5, use = "strike",
		about = "Goes deeper than flint, thrown or thrust."},
	"light_clothes": {name = "Light clothes", mass = 0.8, use = "cool",
		about = "Loose cloth and a hat against the sun. Worn whenever it is hot."},
	"bear_coat": {name = "Bear coat", mass = 6.0, use = "warm",
		about = "The warmest there is. Worn whenever it is cold."},
	"crampons": {name = "Ice claws", mass = 0.7, use = "grip",
		about = "Tied under the boots. Without them one slips and crawls on ice."},
	"lamp": {name = "Storm lamp", mass = 1.4, use = "light",
		about = "No wind and no rain puts it out. It lights the way, and warms whoever carries it."},
}

## Words for what is made but not carried.
const WORDS := {
	"raft": "Slow and steady. Its trunks must be of wood that floats green.",
	"dugout": "One thick trunk, hollowed out. Paddled, and narrow.",
	"karve": "The fastest under sail, and closest to the wind.",
	"tar_hull": "Tar in every seam: steep seas open the hull far less, and what leaks in is little.",
	"storm_sail": "Stands a storm that tears any other sail to rags, and draws closer to the wind.",
	"pennant": "The map shows where a boat with a pennant lies, wherever you are.",
}

## Stations are found, one on an island, and cannot be carried or built. Each is `mended` once, takes
## `fuel` for every load, and works up to `batch` times a recipe at once.
const STATIONS := {
	"kiln": {name = "Kiln", land = "north", mended = {"clay": 4, "stone": 6}, fuel = {"stick": 5}, batch = 5, room = 1.75, tall = 0.9, does = "burning"},
	"furnace": {name = "Furnace", land = "dry", mended = {"clay": 3, "stone": 8, "leather": 1}, fuel = {"charcoal": 4}, batch = 4, room = 1.35, tall = 1.0, does = "melting"},
	"great_loom": {name = "Great loom", land = "tropics", mended = {"rope": 6, "stick": 4}, fuel = {}, batch = 5, room = 1.5, tall = 1.3, does = "weaving"},
	"resin_works": {name = "Resin works", land = "south", mended = {"bronze": 1, "stone": 6}, fuel = {"stick": 5}, batch = 5, room = 1.55, tall = 0.9, does = "simmering"},
	"ice_workshop": {name = "Workshop in the ice", land = "ice", mended = {"rope": 4, "whale_bone": 2}, fuel = {"charcoal": 3}, batch = 1, room = 1.2, tall = 0.9, does = "working"},
}

## Where raw things come from: `land` is the first island that has them, `from` who gives them, and
## `tool` what one must carry. Those from a "seam" are laid out by `Seams`: in the `biomes` of
## `climate.rs`, in a `belt` of latitudes, in a kind of place (`where`), in so many of the cells there
## (`luck`), and `gives` pieces each. The shares are chosen by eye.
const FOUND := {
	"stone": {land = "home", from = "ground"},
	"flint": {land = "home", from = "ground"},
	"stick": {land = "home", from = "ground"},
	"mushroom": {land = "home", from = "ground"},
	"berries": {land = "home", from = "ground"},
	"mussel": {land = "home", from = "ground"},
	"coconut": {land = "dry", from = "ground"},
	"fibre": {land = "home", from = "grass"},
	"timber": {land = "home", from = "trees", tool = "axe"},
	"venison": {land = "home", from = "deer", tool = "spear"},
	"hide": {land = "home", from = "deer", tool = "spear"},
	"bear_hide": {land = "home", from = "black bears", tool = "spear"},
	"fat": {land = "home", from = "black bears", tool = "spear"},
	"great_claw": {land = "home", from = "the great bear", tool = "spear"},
	"trout": {land = "home", from = "water", tool = "rod"},
	"char": {land = "home", from = "water", tool = "rod"},
	"grayling": {land = "home", from = "water", tool = "rod"},
	"salmon": {land = "home", from = "water", tool = "rod"},
	"cod": {land = "home", from = "water", tool = "rod"},
	"herring": {land = "home", from = "water", tool = "rod"},
	"mackerel": {land = "home", from = "water", tool = "rod"},
	"sea_bass": {land = "home", from = "water", tool = "rod"},
	"barbel": {land = "dry", from = "water", tool = "rod"},
	"sea_bream": {land = "dry", from = "water", tool = "rod"},
	"sardine": {land = "dry", from = "water", tool = "rod"},
	"bonito": {land = "dry", from = "water", tool = "rod"},
	"mountain_mullet": {land = "tropics", from = "water", tool = "rod"},
	"snapper": {land = "tropics", from = "water", tool = "rod"},
	"parrotfish": {land = "tropics", from = "water", tool = "rod"},
	"mahi_mahi": {land = "tropics", from = "water", tool = "rod"},
	"clay": {land = "home", from = "seam", biomes = [3, 4, 5, 11], where = "bank", luck = 0.25, gives = 4},
	"pine_root": {land = "north", from = "seam", biomes = [3], where = "wood", luck = 0.035, gives = 3, tool = "axe"},
	"copper_ore": {land = "dry", from = "seam", biomes = [7, 8], where = "slope", luck = 0.05, gives = 3, tool = "pick"},
	"tin_ore": {land = "dry", from = "seam", biomes = [7, 8], where = "slope", luck = 0.03, gives = 2, tool = "pick"},
	"cotton": {land = "dry", from = "seam", biomes = [7, 8], where = "open", luck = 0.04, gives = 4},
	"abaca": {land = "tropics", from = "seam", biomes = [10], where = "wood", luck = 0.03, gives = 4, tool = "bronze_axe"},
	"bark": {land = "tropics", from = "seam", biomes = [9, 10], where = "wood", luck = 0.02, gives = 3},
	"dyewood": {land = "tropics", from = "seam", biomes = [9, 10], where = "wood", luck = 0.02, gives = 3, tool = "axe"},
	"resin": {land = "south", from = "seam", biomes = [4, 5, 6], where = "trunk", belt = [-55.0, -25.0], luck = 0.30, gives = 2, tool = "axe"},
	"amber": {land = "south", from = "seam", biomes = [1], where = "beach", belt = [-55.0, -25.0], luck = 0.02, gives = 1},
	"whale_bone": {land = "ice", from = "seam", biomes = [1, 2, 13, 14], where = "beach", belt = [-90.0, -57.0], luck = 0.02, gives = 2},
}

## `needs` items, `timber` cubic meters of felled trunks lying near, `trunk` the smallest
## diameter of a single trunk, `floats` the heaviest green wood in kg/m³. `place` puts a thing in
## the world instead of the bag; those of the land are built from the build menu. `any` takes one
## item of a sort, `tool` is needed but kept, `by` a workshop or a station close by, `hours` how long
## a station takes, `boats` those that a recipe improves, `after` the thing that gives the idea.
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
	{key = "coat", name = "Leather coat", group = "Clothes", needs = {"leather": 2, "rope": 1}, makes = 1, by = "workbench"},
	{key = "campfire", name = "Campfire", needs = {"stick": 8, "stone": 6}, place = "land"},
	{key = "shelter", name = "Lean-to shelter", needs = {"stick": 14, "rope": 3, "fibre": 10}, place = "land"},
	{key = "anchor", name = "Anchor stone", group = "Boats", needs = {"stone": 6, "rope": 3}, makes = 1},
	{key = "raft", name = "Raft", group = "Boats", needs = {"rope": 8, "cloth": 3}, timber = 2.2, floats = 940.0, place = "water"},
	{key = "dugout", name = "Dugout canoe", group = "Boats", needs = {"stone": 4}, timber = 1.2, trunk = 0.55, place = "water"},
	{key = "karve", name = "Sailing boat", group = "Boats", needs = {"rope": 14, "cloth": 12}, timber = 5.0, place = "water"},
	{key = "pick", name = "Stone pick", group = "Tools", needs = {"stick": 1, "stone": 2, "rope": 1}, makes = 1},
	{key = "light_clothes", name = "Light clothes", group = "Clothes", needs = {"cloth": 3, "rope": 1}, makes = 1},
	{key = "bear_coat", name = "Bear coat", group = "Clothes", needs = {"bear_hide": 2, "leather": 1, "rope": 2}, makes = 1, by = "workbench", after = "bear_hide"},
	{key = "crampons", name = "Ice claws", group = "Clothes", needs = {"great_claw": 1, "leather": 1, "rope": 1}, makes = 1, by = "workbench", after = "great_claw"},
	{key = "tar", name = "Tar", group = "Materials", needs = {"pine_root": 3}, makes = 2, by = "kiln", hours = 2.0, after = "pine_root"},
	{key = "charcoal", name = "Charcoal", group = "Materials", needs = {"stick": 6}, makes = 4, by = "kiln", hours = 3.0, after = "pine_root"},
	{key = "crucible", name = "Crucible", group = "Materials", needs = {"clay": 2}, makes = 1, by = "kiln", hours = 2.0, after = "clay"},
	{key = "salve", name = "Salve", group = "Tools", needs = {"tar": 1, "fat": 2}, makes = 2, fire = true, after = "tar"},
	{key = "tar_hull", name = "Tarred hull", group = "Boats", needs = {"tar": 8, "rope": 4}, boats = ["karve"], after = "tar"},
	{key = "copper", name = "Copper", group = "Materials", needs = {"copper_ore": 3, "crucible": 1}, makes = 2, by = "furnace", hours = 2.0, after = "copper_ore"},
	{key = "bronze", name = "Bronze", group = "Materials", needs = {"copper_ore": 3, "tin_ore": 1, "crucible": 1}, makes = 3, by = "furnace", hours = 2.0, after = "tin_ore"},
	{key = "pot", name = "Copper pot", group = "Tools", needs = {"copper": 2}, makes = 1, by = "workbench", after = "copper"},
	{key = "stew", name = "Stew", group = "Food", needs = {"venison": 1, "mushroom": 2}, makes = 1, fire = true, tool = "pot", after = "pot"},
	{key = "bronze_axe", name = "Bronze axe", group = "Tools", needs = {"bronze": 2, "stick": 1, "rope": 1}, makes = 1, by = "workbench", after = "bronze"},
	{key = "bronze_spear", name = "Bronze spear", group = "Tools", needs = {"bronze": 1, "stick": 2, "rope": 1}, makes = 1, by = "workbench", after = "bronze"},
	{key = "sailcloth", name = "Sailcloth", group = "Materials", needs = {"cotton": 4, "abaca": 3}, makes = 1, by = "great_loom", hours = 2.0, after = "abaca"},
	{key = "draught", name = "Bitter draught", group = "Tools", needs = {"bark": 2, "coconut": 1}, makes = 1, fire = true, after = "bark"},
	{key = "proofed", name = "Proofed cloth", group = "Materials", needs = {"sailcloth": 1, "resin": 2}, makes = 1, by = "resin_works", hours = 2.0, after = "resin"},
	{key = "dye", name = "Red dye", group = "Materials", needs = {"dyewood": 2}, makes = 2, by = "resin_works", hours = 2.0, after = "dyewood"},
	{key = "storm_sail", name = "Storm sail", group = "Boats", needs = {"proofed": 5, "rope": 4}, boats = ["karve"], after = "proofed"},
	{key = "pennant", name = "Red pennant", group = "Boats", needs = {"cloth": 1, "dye": 1, "stick": 1}, boats = ["raft", "dugout", "karve"], after = "dye"},
	{key = "lamp", name = "Storm lamp", group = "Tools", needs = {"bronze": 2, "amber": 2, "whale_bone": 2}, makes = 1, by = "ice_workshop", hours = 3.0, after = "whale_bone"},
]


## All that can be had on some of the islands, by asking again until nothing new comes. Without
## `gates` one gets everywhere at once. `never` is left out: what needs it is out of reach too.
static func reach(lands: Array, gates := true, never := "") -> Dictionary:
	var have := {}
	var there := {}
	var before := -1
	while before != have.size() + there.size():
		before = have.size() + there.size()
		for land in LANDS:
			if land.key in lands and (not gates or land.needs.all(func(k: String) -> bool: return have.has(k))):
				there[land.key] = true
		for key: String in FOUND:
			var rule: Dictionary = FOUND[key]
			if key != never and there.has(rule.land) and (not rule.has("tool") or have.has(rule.tool)):
				have[key] = true
		for kind: String in Furniture.ALL:
			if _met(Furniture.ALL[kind], have):
				have[kind] = true
		for kind: String in STATIONS:
			var s: Dictionary = STATIONS[kind]
			if there.has(s.land) and _all(s.mended, have) and _all(s.fuel, have):
				have[kind] = true
		for r: Dictionary in RECIPES:
			if r.key != never and _met(r, have):
				have[r.key] = true
	for key: String in there:
		have["land " + key] = true
	return have


static func _all(needs: Dictionary, have: Dictionary) -> bool:
	return needs.keys().all(func(k: String) -> bool: return have.has(k))


static func _met(r: Dictionary, have: Dictionary) -> bool:
	if not _all(r.needs, have) or r.has("timber") and not have.has("timber") or r.has("fire") and not have.has("campfire"):
		return false
	if r.has("by") and not have.has(r.by) or r.has("tool") and not have.has(r.tool):
		return false
	if r.has("any") and not THINGS.keys().any(func(k: String) -> bool: return THINGS[k].get("sort", "") == r.any and have.has(k)):
		return false
	return not r.has("boats") or r.boats.any(func(k: String) -> bool: return have.has(k))
