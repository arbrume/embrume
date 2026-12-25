## The build mode: a ghost of the piece to come, and the bar that tells what it takes.
class_name Builder
extends Node3D

signal said(text: String)

const GROUPS: Array[String] = ["Shelter", "Fire", "Storage", "Workshops"]
const FAR := 4.5

var active := false
var player: Player
var crafting: Crafting
var landscape: Landscape

var _group := 0
## The kind picked in each group.
var _picked := [0, 0, 0, 0]
var _turn := 0
var _plan := {}
var _ghost := Node3D.new()
var _shown := ""
var _good: ShaderMaterial
var _bad: ShaderMaterial


func setup(who: Player, craft: Crafting, land: Landscape) -> void:
	player = who
	crafting = craft
	landscape = land
	add_child(_ghost)
	_good = _tint(Color(0.45, 0.85, 1.0))
	_bad = _tint(Color(1.0, 0.30, 0.20))


func _tint(color: Color) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/ghost.gdshader")
	material.set_shader_parameter("tint", color)
	return material


## The kinds of a group: pieces of buildings first.
static func kinds(group: int) -> Array:
	var out := Pieces.ALL.keys() if group == 0 else []
	return out + Furniture.ALL.keys().filter(func(k: String) -> bool: return Furniture.ALL[k].group == GROUPS[group])


func kind() -> String:
	return kinds(_group)[_picked[_group]]


static func facts(which: String) -> Dictionary:
	return Pieces.ALL[which] if Pieces.ALL.has(which) else Furniture.ALL[which]


func open(on: bool) -> void:
	active = on
	_ghost.visible = false
	_shown = ""


## Picks a kind by name, wherever it is.
func pick(which: String) -> void:
	for g in GROUPS.size():
		var at := kinds(g).find(which)
		if at >= 0:
			_group = g
			_picked[g] = at


## Handles a key or a button of the build mode; false when it is none of its own.
func handle(event: InputEvent) -> bool:
	if event is InputEventMouseButton and event.pressed:
		var step: int = {MOUSE_BUTTON_WHEEL_DOWN: 1, MOUSE_BUTTON_WHEEL_UP: -1}.get(event.button_index, 0)
		if step != 0:
			_picked[_group] = posmod(_picked[_group] + step, kinds(_group).size())
			return true
		if event.button_index == MOUSE_BUTTON_LEFT:
			place()
			return true
		if event.button_index == MOUSE_BUTTON_RIGHT:
			open(false)
			return true
	if event.is_action_pressed("hoist"):
		_turn += 1
		return true
	if event.is_action_pressed("remove"):
		remove()
		return true
	if event is InputEventKey and event.pressed:
		var number: int = event.physical_keycode - KEY_1
		if number >= 0 and number < GROUPS.size():
			_group = number
			return true
	return false


func follow() -> void:
	if not active:
		return
	if player.boat or player.swimming:
		open(false)
		return
	var which := kind()
	var forward := player.ahead()
	if Pieces.ALL.has(which):
		_plan = crafting.building.plan(which, player.sight(), forward, _turn)
	else:
		_plan = _spot(which, player.sight(), forward)
	if landscape.cave.near(player.position) or _plan.has("at") and landscape.cave.near(_plan.at.origin):
		_plan.problem = "nothing holds in the rock of the cave"
	var missing := crafting.can_make(facts(which))
	_plan.missing = missing
	if _plan.problem == "" and missing != "":
		_plan.problem = missing
	_ghost.visible = _plan.has("at")
	if not _plan.has("at"):
		return
	if _shown != which:
		_shown = which
		for child in _ghost.get_children():
			child.queue_free()
		if Pieces.ALL.has(which):
			_add_ghost(crafting.building.mesh(which), Transform3D())
			if which == "doorway":
				_add_ghost(crafting.building.mesh("door"), Transform3D(Basis(), Vector3(-0.51, 0, 0)))
		else:
			var node := Node3D.new()
			Furniture.build(which, node, landscape)
			for part in node.get_children():
				if part is MeshInstance3D:
					_add_ghost(part.mesh, part.transform)
			node.free()
	_ghost.global_transform = _plan.at
	for part: MeshInstance3D in _ghost.get_children():
		part.material_override = _good if _plan.problem == "" else _bad


func _add_ghost(mesh: Mesh, at: Transform3D) -> void:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.transform = at
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost.add_child(part)


## Where a thing would stand: on the ground or the floor that one looks at.
func _spot(which: String, eye: Vector3, forward: Vector3) -> Dictionary:
	var at := eye + forward * FAR
	var ground := 0.0
	for k in 40:
		at = eye + forward * (0.6 + k * (FAR - 0.6) / 39.0)
		ground = crafting.building.stand(at, landscape.world.height(at.x, at.z))
		if at.y <= ground + 0.02:
			break
	var out := {at = Transform3D(Basis(Vector3.UP, player.yaw + _turn * PI / 12.0), Vector3(at.x, ground, at.z)), problem = ""}
	var room: float = maxf(Furniture.ALL[which].room, 0.3)
	var place: Vector3 = out.at.origin
	if ground < 0.25:
		out.problem = "too close to the water"
	elif not crafting.building.under(place) and landscape.world.normal(at.x, at.z).y < 0.86:
		out.problem = "too steep here"
	elif Vector2(place.x - player.position.x, place.z - player.position.z).length() < room + 0.3:
		out.problem = "too close to you"
	elif crafting.building.push_out(place, room * 0.7).distance_to(place) > 0.02:
		out.problem = "a wall is in the way"
	elif landscape.forest.holds(place + Vector3(0, 0.3, 0), room * 0.6):
		out.problem = "a rock or a trunk is in the way"
	for t in landscape.world.trees_near(at.x, at.z, room + 1.0):
		if t.z > 2.0 and Vector2(t.x - at.x, t.y - at.z).length() < room + crafting.woods.diameter(int(t.w), t.z) * 0.5:
			out.problem = "a tree is in the way"
	for p in crafting.places:
		if p.node.global_position.distance_to(place) < room + maxf(Furniture.ALL[p.kind].room, 0.3):
			out.problem = "something stands there"
	return out


## Builds what the ghost shows; tells why when it cannot.
func place() -> bool:
	follow()
	var which := kind()
	if _plan.problem != "":
		said.emit("%s: %s" % [facts(which).name, _plan.problem])
		return false
	crafting.pay(facts(which))
	if Pieces.ALL.has(which):
		crafting.building.place(which, _plan)
	else:
		crafting.put(which, _plan.at.origin, _plan.at.basis.get_euler().y)
	player.body.act("build")
	landscape.sounds.chop()
	return true


## Takes down what one looks at. Of a piece, half of what it was made of comes back.
func remove() -> bool:
	var thing := crafting.thing(player.sight(), player.ahead())
	if not thing.is_empty():
		crafting.take_away(thing)
		return true
	var piece := crafting.building.aimed(player.sight(), player.ahead())
	if piece.is_empty():
		said.emit("Look at what is to come down.")
		return false
	var gone := crafting.building.remove(piece)
	for down in gone:
		var needs: Dictionary = Pieces.ALL[down].needs
		for key: String in needs:
			player.gain(key, floori(needs[key] * 0.5))
	landscape.sounds.chop()
	if gone.size() > 1:
		said.emit("%d pieces came down." % gone.size())
	return true


## The bar: groups, the piece picked, what it takes, and what keeps it from being built.
func words() -> Array[String]:
	var groups := ""
	for g in GROUPS.size():
		groups += ("[%d] %s" if g != _group else "[%d] ▸%s◂") % [g + 1, GROUPS[g]] + ("     " if g < 3 else "")
	var what := facts(kind())
	return [groups, "%s   (%d of %d)" % [what.name, _picked[_group] + 1, kinds(_group).size()], Items.describe(what), _plan.get("problem", "")]
