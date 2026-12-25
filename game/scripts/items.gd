## What can be carried and made, as the rest of the game asks for it. The data are in `Graph`.
class_name Items

const ALL := Graph.THINGS
const RECIPES := Graph.RECIPES
## Sorts of recipes, in the order of their tabs.
const GROUPS: Array[String] = ["Tools", "Materials", "Food", "Boats", "Clothes"]


## What a thing is good for or where it is found; empty for nothing to tell.
static func about(key: String) -> String:
	return ALL[key].get("about", "") if ALL.has(key) else Graph.WORDS.get(key, "")


## The name of the workshop or the station that a recipe needs.
static func work(by: String) -> String:
	return Graph.STATIONS[by].name if Graph.STATIONS.has(by) else Furniture.ALL[by].name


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
		parts.append("a " + work(recipe.by).to_lower())
	if recipe.has("fire"):
		parts.append("a fire")
	if recipe.get("place", "") == "water":
		parts.append("shallow water")
	return ", ".join(parts)
