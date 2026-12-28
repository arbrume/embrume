## The screen of the bag: what is carried on the left, and beside it what can be made of it, or
## the store that is open. One picks a recipe in the grid, sees what it takes, and makes it.
class_name Bag
extends PanelContainer

const INK := Color(0.95, 0.94, 0.90)
const DIM := Color(0.95, 0.94, 0.90, 0.62)
const GOLD := Color(0.93, 0.74, 0.36)
const LACKS := Color(0.97, 0.52, 0.42)
const ENOUGH := Color(0.62, 0.85, 0.55)
const SLOT := 88.0
## Slots drawn even when the bag holds less.
const LEAST := 30

var player: Player
var crafting: Crafting
## The recipe looked at, an index in `Items.RECIPES`.
var recipe := 0
## How many to make at once.
var times := 1
## The item picked in the bag; empty for none.
var picked := ""

var _group := "All"
## The open store, or nothing.
var _store := {}
## The workshop or station at which one works; its recipes alone are shown.
var _work := ""
## Nothing that one knows is made at that workshop.
var _idle := false
var _seen := 0
var _wait := 0.0
var _weight := _label(17)
var _bag_grid := _grid(5)
var _item := VBoxContainer.new()
var _title := _label(24)
var _tabs := HBoxContainer.new()
var _side_grid := _grid(4)
var _side_scroll := ScrollContainer.new()
var _side := VBoxContainer.new()
var _detail := VBoxContainer.new()


func setup(who: Player, craft: Crafting) -> void:
	player = who
	crafting = craft


func _init() -> void:
	custom_minimum_size = Vector2(1340, 740)
	add_theme_stylebox_override("panel", _box(Color(0.06, 0.08, 0.09, 0.93), 10))
	visible = false
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 26)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 34)
	var left := VBoxContainer.new()
	var head := HBoxContainer.new()
	var name_of := _label(24)
	name_of.text = "Bag"
	name_of.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name_of)
	head.add_child(_weight)
	left.add_child(head)
	left.add_child(_scrolled(_bag_grid, ScrollContainer.new(), Vector2(5 * (SLOT + 6) + 8, 566)))
	_item.custom_minimum_size.y = 84
	left.add_child(_item)
	_side.add_child(_title)
	_tabs.add_theme_constant_override("separation", 4)
	_side.add_child(_tabs)
	_side.add_child(_scrolled(_side_grid, _side_scroll, Vector2(4 * (SLOT + 6) + 8, 566)))
	for column: VBoxContainer in [left, _side, _detail]:
		column.add_theme_constant_override("separation", 12)
		columns.add_child(column)
	_detail.custom_minimum_size.x = 340
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(columns)
	add_child(margin)


static func icon(key: String) -> Texture2D:
	return load("res://icons/%s.png" % key)


static func _box(color: Color, round_by := 6, edge := Color.TRANSPARENT) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(round_by)
	if edge.a > 0.0:
		box.border_color = edge
		box.set_border_width_all(2)
	return box


static func _label(size: int, color := INK) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label


static func _grid(columns: int) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	return grid


static func _scrolled(inside: Control, scroll: ScrollContainer, size: Vector2) -> ScrollContainer:
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = size
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(inside)
	return scroll


static func _picture(key: String, side: float) -> TextureRect:
	var picture := TextureRect.new()
	picture.texture = icon(key)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.custom_minimum_size = Vector2(side, side)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return picture


## A button that leaves the keys alone, or Tab would walk through the buttons, not close the bag.
static func _button(text: String, act: Callable, size := 17) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", size)
	button.add_theme_stylebox_override("normal", _box(Color(1, 1, 1, 0.09)))
	button.add_theme_stylebox_override("hover", _box(Color(1, 1, 1, 0.18)))
	button.add_theme_stylebox_override("pressed", _box(Color(1, 1, 1, 0.24)))
	button.add_theme_stylebox_override("disabled", _box(Color(1, 1, 1, 0.04)))
	for box: String in ["normal", "hover", "pressed", "disabled"]:
		var style: StyleBoxFlat = button.get_theme_stylebox(box)
		style.content_margin_left = 12
		style.content_margin_right = 12
		style.content_margin_top = 6
		style.content_margin_bottom = 6
	button.pressed.connect(act)
	return button


## A square of a grid: the picture of a thing and how many. Without a key it is an empty square.
func _slot(key: String, count: String, tip: String, chosen: bool, bright: bool) -> Button:
	var slot := Button.new()
	slot.focus_mode = Control.FOCUS_NONE
	slot.custom_minimum_size = Vector2(SLOT, SLOT)
	slot.tooltip_text = tip
	slot.set_meta("key", key)
	var edge := GOLD if chosen else Color.TRANSPARENT
	slot.add_theme_stylebox_override("normal", _box(Color(1, 1, 1, 0.07), 6, edge))
	slot.add_theme_stylebox_override("hover", _box(Color(1, 1, 1, 0.16), 6, edge))
	slot.add_theme_stylebox_override("pressed", _box(Color(1, 1, 1, 0.22), 6, edge))
	slot.add_theme_stylebox_override("disabled", _box(Color(1, 1, 1, 0.03)))
	if key == "":
		slot.disabled = true
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return slot
	var picture := _picture(key, SLOT - 16)
	picture.position = Vector2(8, 6)
	picture.modulate = Color.WHITE if bright else Color(0.75, 0.75, 0.75, 0.5)
	slot.add_child(picture)
	var number := _label(17)
	number.text = count
	number.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	number.add_theme_constant_override("outline_size", 5)
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	number.position = Vector2(6, SLOT - 28)
	number.size = Vector2(SLOT - 13, 24)
	number.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(number)
	return slot


static func _empty(list: Node) -> void:
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()


func open(store := {}) -> void:
	_work = store.get("work", "")
	_idle = false
	_store = {} if _work != "" else store
	picked = ""
	times = 1
	if _work != "":
		_group = "All"
		var offered := range(Items.RECIPES.size()).filter(func(k: int) -> bool: return _made_here(Items.RECIPES[k]))
		_idle = offered.is_empty()
		var ready := offered.filter(func(k: int) -> bool: return crafting.can_make(Items.RECIPES[k]) == "")
		if not offered.is_empty() and not recipe in ready:
			recipe = (offered if ready.is_empty() else ready)[0]
	elif _store.is_empty() and crafting.can_make(Items.RECIPES[recipe]) != "":
		for k in Items.RECIPES.size():
			if Items.RECIPES[k].get("place", "") != "land" and crafting.can_make(Items.RECIPES[k]) == "":
				recipe = k
				break
	visible = true
	fill()


## What the screen shows, as a number that changes with it.
func _state() -> int:
	var marks: Array = [player.bag, player.held(), _store.get("store", {})]
	for r: Dictionary in Items.RECIPES:
		marks.append(crafting.can_make(r) == "")
	marks.append(crafting.needs_of(Items.RECIPES[recipe], times))
	return marks.hash()


## Fires burn down and trunks come and go while one looks.
func _process(delta: float) -> void:
	_wait -= delta
	if visible and _wait < 0.0 and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_wait = 0.4
		if _state() != _seen:
			fill()


func fill() -> void:
	if picked != "" and not player.has(picked):
		picked = ""
	_seen = _state()
	_weight.text = "%.1f kg" % player.weight()
	_empty(_bag_grid)
	for key: String in player.bag:
		var what: Dictionary = Items.ALL[key]
		var fits := _store.is_empty() or _room(key) > 0
		var slot := _slot(key, str(player.bag[key]) if player.bag[key] > 1 else "", what.name, key == picked, fits)
		if key.trim_prefix("bronze_") == player.held() and player.bronze(player.held()) == key.begins_with("bronze_"):
			slot.add_child(_mark("in hand"))
		slot.disabled = not fits
		slot.pressed.connect(_click.bind(key))
		slot.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.pressed and (event.button_index == MOUSE_BUTTON_RIGHT or event.double_click and _store.is_empty()):
				if _store.is_empty():
					use(key)
				else:
					move(key, 1))
		_bag_grid.add_child(slot)
	for k in LEAST - player.bag.size():
		_bag_grid.add_child(_slot("", "", "", false, false))
	_fill_item()
	_empty(_side_grid)
	_empty(_detail)
	_empty(_tabs)
	_detail.visible = _store.is_empty()
	_tabs.visible = _store.is_empty() and _work == ""
	_side_grid.columns = 4 if _store.is_empty() else 7
	_side_scroll.custom_minimum_size.x = _side_grid.columns * (SLOT + 6) + 8
	if _store.is_empty():
		_fill_recipes()
		_fill_detail()
	else:
		_fill_store()


func _mark(text: String) -> Label:
	var mark := _label(12, GOLD)
	mark.text = text
	mark.position = Vector2(7, 3)
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return mark


func _click(key: String) -> void:
	if _store.is_empty():
		picked = key if picked != key else ""
		fill()
	else:
		move(key, player.bag.get(key, 0))


## Eats a food, or takes a tool in the hand.
func use(key: String) -> void:
	if Items.ALL[key].has("food"):
		player.eat(key)
	elif key in Player.TOOLS:
		player.take_tool(Player.TOOLS.find(key))
	elif key.begins_with("bronze_"):
		player.take_tool(Player.TOOLS.find(key.trim_prefix("bronze_")))
	elif key == "draught":
		player.drink()
	elif key == "bandage" or key == "salve":
		player.fighting.bandage(key)
	fill()


## The item picked, under the bag: what it is and what one can do with it.
func _fill_item() -> void:
	_empty(_item)
	if not _store.is_empty() or picked == "":
		var tip := _label(15, DIM)
		tip.text = "A click moves all of a kind over, a right click one of it." if not _store.is_empty() else "Click a thing to look at it. A double click eats a food or takes a tool in the hand."
		tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_item.add_child(tip)
		return
	var what: Dictionary = Items.ALL[picked]
	var row := HBoxContainer.new()
	var name_of := _label(19)
	name_of.text = what.name
	name_of.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_of)
	if what.has("food"):
		row.add_child(_button("Eat", use.bind(picked)))
	elif picked in ["bandage", "salve", "draught"]:
		row.add_child(_button("Drink" if picked == "draught" else "Put on", use.bind(picked)))
	elif picked in Player.TOOLS and player.held() != picked:
		row.add_child(_button("Take in the hand", use.bind(picked)))
	_item.add_child(row)
	var words := _label(15, DIM)
	words.text = "%.2f kg each" % what.mass + (", food +%d" % int(what.food) if what.has("food") else "") + (".  " + Items.about(picked) if Items.about(picked) != "" else ".")
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_item.add_child(words)


func _fill_recipes() -> void:
	_title.text = "Make" if _work == "" else Items.work(_work)
	for group: String in ["All"] + Items.GROUPS:
		var tab := _button(group, func() -> void:
			_group = group
			fill(), 15)
		if group == _group:
			tab.add_theme_stylebox_override("normal", tab.get_theme_stylebox("pressed"))
			tab.add_theme_color_override("font_color", GOLD)
		for box: String in ["normal", "hover", "pressed"]:
			tab.get_theme_stylebox(box).content_margin_left = 9
			tab.get_theme_stylebox(box).content_margin_right = 9
		_tabs.add_child(tab)
	for k in Items.RECIPES.size():
		var r: Dictionary = Items.RECIPES[k]
		if not _made_here(r) or _group != "All" and r.group != _group:
			continue
		var most := crafting.most(r)
		var slot := _slot(r.key, "×%d" % most if most > 1 else "", r.name, k == recipe, most > 0)
		if r.has("by"):
			var at := _picture(r.by, 26)
			at.position = Vector2(4, 4)
			at.modulate.a = 0.9 if most > 0 else 0.5
			slot.add_child(at)
		slot.pressed.connect(choose.bind(k))
		slot.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.double_click and event.button_index == MOUSE_BUTTON_LEFT:
				recipe = k
				times = 1
				make())
		_side_grid.add_child(slot)


## Whether a recipe is shown: all of them in the bag, at a workshop what one makes there.
func _made_here(r: Dictionary) -> bool:
	if r.get("place", "") == "land" or not _thought_of(r):
		return false
	if _work == "" or r.get("by", "") == _work:
		return true
	return _work == "workbench" and not r.has("by") and not r.has("fire") and r.group in ["Tools", "Materials", "Clothes"]


## A recipe of later islands comes to mind with the first find that it needs.
func _thought_of(r: Dictionary) -> bool:
	return not r.has("after") or player.known.has(r.after)


func choose(which: int) -> void:
	if which != recipe:
		recipe = which
		times = 1
	fill()


func _fill_detail() -> void:
	if _idle:
		var none := _label(17, DIM)
		none.text = "You know nothing yet that is made here."
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		none.custom_minimum_size.x = 340
		_detail.add_child(none)
		return
	var r: Dictionary = Items.RECIPES[recipe]
	var most := crafting.most(r)
	times = clampi(times, 1, maxi(most, 1))
	var picture := _picture(r.key, 128)
	picture.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_detail.add_child(picture)
	var name_of := _label(23)
	name_of.text = r.name
	_detail.add_child(name_of)
	if Items.about(r.key) != "":
		var about := _label(15, DIM)
		about.text = Items.about(r.key)
		about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		about.custom_minimum_size.x = 340
		_detail.add_child(about)
	for need: Dictionary in crafting.needs_of(r, times):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		row.add_child(_picture(need.icon, 40))
		var what := _label(17)
		what.text = need.name
		what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(what)
		var have := _label(17, ENOUGH if need.met else LACKS)
		have.text = need.have
		row.add_child(have)
		_detail.add_child(row)
	var space := Control.new()
	space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail.add_child(space)
	var problem := crafting.can_make(r)
	if problem != "":
		if r.has("by") and not r.has("hours") and problem == Crafting.no_workshop(r.by):
			problem += ": press B, then %d, to build one" % (Builder.GROUPS.find(Furniture.ALL[r.by].group) + 1)
		var why := _label(16, LACKS)
		why.text = problem.left(1).to_upper() + problem.substr(1)
		why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		why.custom_minimum_size.x = 340
		_detail.add_child(why)
	elif most > 1:
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 8)
		var number := _label(20)
		number.text = str(times)
		number.custom_minimum_size.x = 56
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(_button(" − ", _count.bind(-1)))
		row.add_child(number)
		row.add_child(_button(" + ", _count.bind(1)))
		row.add_child(_button("All %d" % most, _count.bind(most)))
		_detail.add_child(row)
	var go := _button("Make" if times == 1 else "Make %d" % times, make, 21)
	go.disabled = problem != ""
	go.custom_minimum_size.y = 52
	go.add_theme_stylebox_override("normal", _box(GOLD.darkened(0.45)))
	go.add_theme_stylebox_override("hover", _box(GOLD.darkened(0.3)))
	_detail.add_child(go)
	var tip := _label(14, DIM)
	tip.text = "Shelters, fires, storage and workshops are built in the world: close the bag and press B."
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.custom_minimum_size.x = 340
	_detail.add_child(tip)


func _count(by: int) -> void:
	times = clampi(times + by, 1, maxi(crafting.most(Items.RECIPES[recipe]), 1))
	fill()


## Makes what is looked at; a boat is launched, and the bag closes to show it.
func make() -> void:
	var r: Dictionary = Items.RECIPES[recipe]
	var afloat: bool = r.has("place") and crafting.can_make(r) == ""
	crafting.make(r, times)
	times = 1
	if afloat:
		crafting.launched.emit()
	else:
		fill()


func _inside() -> float:
	var sum := 0.0
	for key: String in _store.store:
		sum += Items.ALL[key].mass * _store.store[key]
	return sum


## How many of a thing still fit in the open store.
func _room(key: String) -> int:
	var what: Dictionary = Furniture.ALL[_store.kind]
	if not key in what.get("only", [key]):
		return 0
	return maxi(floori((what.holds - _inside() + 0.001) / Items.ALL[key].mass), 0)


## Moves things from the bag to the open store, as many as fit; back for a count below zero.
func move(key: String, count: int) -> void:
	if count > 0:
		count = mini(mini(count, player.bag.get(key, 0)), _room(key))
	else:
		count = -mini(-count, _store.store.get(key, 0))
	if count == 0:
		return
	_store.store[key] = _store.store.get(key, 0) + count
	if _store.store[key] <= 0:
		_store.store.erase(key)
	player.gain(key, -count)
	fill()


func _fill_store() -> void:
	var what: Dictionary = Furniture.ALL[_store.kind]
	_title.text = "%s — %.1f of %.0f kg" % [what.name, _inside(), what.holds]
	for key: String in _store.store:
		var count: int = _store.store[key]
		var slot := _slot(key, str(count) if count > 1 else "", Items.ALL[key].name, false, true)
		slot.pressed.connect(move.bind(key, -count))
		slot.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
				move(key, -1))
		_side_grid.add_child(slot)
	for k in 42 - _store.store.size():
		_side_grid.add_child(_slot("", "", "", false, false))


## Clicks the slot of a thing, in the bag or beside it; false when there is none or it is off.
func press(key: String, beside := false) -> bool:
	for slot: Button in (_side_grid if beside else _bag_grid).get_children():
		if slot.get_meta("key") == key:
			if slot.disabled:
				return false
			slot.pressed.emit()
			return true
	return false
