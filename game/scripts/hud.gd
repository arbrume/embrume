## Everything drawn over the picture: gauges, wind and compass, the bag, the map.
class_name Hud
extends CanvasLayer

const INK := Color(0.95, 0.94, 0.90)
const SHADE := Color(0.05, 0.07, 0.08, 0.62)

var player: Player
var sky: Sky3D
var landscape: Landscape
var crafting: Crafting
var explored: Image
var map_open := false
var bag_open := false

var _gauges := {}
var _hint := Label.new()
var _message := Label.new()
var _message_time := 0.0
var _air := Label.new()
var _boat := Label.new()
var _panel := PanelContainer.new()
var _bag_list := VBoxContainer.new()
var _made_list := VBoxContainer.new()
var _map := TextureRect.new()
var _marker := Polygon2D.new()
var _explored_texture: ImageTexture
var _dial := Control.new()
var builder: Builder
## The store that is open beside the bag, if any.
var _store := {}
var _bar := PanelContainer.new()
var _bar_lines: Array[Label] = []
var _tools := Label.new()
var _lesson := PanelContainer.new()
var _lesson_title := Label.new()
var _lesson_text := Label.new()


func setup(who: Player, air: Sky3D, land: Landscape, craft: Crafting) -> void:
	player = who
	sky = air
	landscape = land
	crafting = craft
	explored = Image.create(128, 128, false, Image.FORMAT_L8)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_build_gauges(root)
	_build_texts(root)
	_build_bag(root)
	_build_map(root)
	_build_bar(root)
	_build_lesson(root)
	player.said.connect(say)
	crafting.said.connect(say)
	crafting.opened.connect(open_store)


func _style(color: Color, round_by := 4) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(round_by)
	return box


func _build_gauges(root: Control) -> void:
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	column.position = Vector2(28, -132)
	column.grow_vertical = Control.GROW_DIRECTION_BEGIN
	column.add_theme_constant_override("separation", 7)
	root.add_child(column)
	for g: Array in [["health", "Health", Color(0.74, 0.25, 0.21)], ["food", "Food", Color(0.78, 0.60, 0.25)], ["warmth", "Warmth", Color(0.86, 0.45, 0.20)], ["stamina", "Stamina", Color(0.40, 0.62, 0.42)]]:
		var row := HBoxContainer.new()
		var label := _label(15)
		label.text = g[1]
		label.custom_minimum_size.x = 70
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(200, 11)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.show_percentage = false
		bar.add_theme_stylebox_override("fill", _style(g[2]))
		bar.add_theme_stylebox_override("background", _style(SHADE))
		row.add_child(label)
		row.add_child(bar)
		column.add_child(row)
		_gauges[g[0]] = bar


func _label(size: int) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", INK)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	return label


func _build_texts(root: Control) -> void:
	_hint = _label(19)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_hint.position += Vector2(-300, 60)
	_hint.custom_minimum_size.x = 600
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_hint)
	_message = _label(23)
	_message.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_message.position += Vector2(-400, 130)
	_message.custom_minimum_size.x = 800
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_message)
	_air = _label(16)
	_air.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_air.position += Vector2(-330, 24)
	_air.custom_minimum_size.x = 300
	_air.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	root.add_child(_air)
	_boat = _label(18)
	_boat.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_boat.position += Vector2(-350, -130)
	_boat.custom_minimum_size.x = 320
	_boat.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	root.add_child(_boat)
	_dial.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_dial.position += Vector2(0, 58)
	_dial.draw.connect(_draw_dial)
	root.add_child(_dial)
	var dot := ColorRect.new()
	dot.color = Color(1, 1, 1, 0.55)
	dot.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	dot.offset_right = 3
	dot.offset_bottom = 3
	# A captured pointer sits on the dot, which would keep every motion and click for itself.
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dot)


## A compass that turns with the head; the arrow shows where the wind blows to.
func _draw_dial() -> void:
	var turn := player.camera.global_rotation.y
	var font := ThemeDB.fallback_font
	_dial.draw_circle(Vector2.ZERO, 36, SHADE)
	for k in 4:
		var at := Vector2(sin(k * PI / 2 + turn), -cos(k * PI / 2 + turn)) * 27.0
		_dial.draw_string(font, at + Vector2(-5, 5), ["N", "E", "S", "W"][k], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, INK if k > 0 else Color(0.95, 0.45, 0.35))
	var to := sky.wind.rotated(turn).normalized()
	var long := clampf(5.0 + sky.wind.length() * 0.9, 6.0, 20.0)
	var color := Color(0.60, 0.82, 0.95)
	_dial.draw_line(-to * long, to * long, color, 2.5, true)
	var side := Vector2(-to.y, to.x)
	_dial.draw_colored_polygon(PackedVector2Array([to * (long + 6), to * long + side * 5, to * long - side * 5]), color)


func _build_bag(root: Control) -> void:
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_panel.custom_minimum_size = Vector2(980, 560)
	_panel.position += Vector2(-490, -280)
	_panel.add_theme_stylebox_override("panel", _style(Color(0.06, 0.08, 0.09, 0.90), 8))
	_panel.visible = false
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 26)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 40)
	for list: VBoxContainer in [_bag_list, _made_list]:
		var scroll := ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.custom_minimum_size = Vector2(340 if list == _bag_list else 540, 540)
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list.add_theme_constant_override("separation", 6)
		scroll.add_child(list)
		columns.add_child(scroll)
	margin.add_child(columns)
	_panel.add_child(margin)
	root.add_child(_panel)


func _panel_at(root: Control, panel: PanelContainer, inside: Control) -> void:
	panel.add_theme_stylebox_override("panel", _style(Color(0.06, 0.08, 0.09, 0.72), 8))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.visible = false
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	margin.add_child(inside)
	panel.add_child(margin)
	root.add_child(panel)


## The bar of the build mode, and the tools at hand.
func _build_bar(root: Control) -> void:
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for size: int in [16, 23, 16, 17, 14]:
		var line := _label(size)
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		line.custom_minimum_size.x = 720
		_bar_lines.append(line)
		column.add_child(line)
	_bar_lines[3].add_theme_color_override("font_color", Color(0.98, 0.62, 0.45))
	_bar_lines[4].text = "Click build   ·   Wheel choose   ·   R turn   ·   X take down   ·   B or right click leave"
	_bar_lines[4].modulate.a = 0.75
	_panel_at(root, _bar, column)
	_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_bar.offset_bottom = -26
	_tools = _label(15)
	_tools.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_tools.position = Vector2(28, -262)
	_tools.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.add_child(_tools)


func _build_lesson(root: Control) -> void:
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.custom_minimum_size.x = 400
	column.add_theme_constant_override("separation", 6)
	_lesson_title = _label(20)
	_lesson_text = _label(17)
	_lesson_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lesson_text.custom_minimum_size.x = 400
	column.add_child(_lesson_title)
	column.add_child(_lesson_text)
	_panel_at(root, _lesson, column)
	_lesson.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_lesson.position = Vector2(26, 26)


## Shows a step of the tutorial, or nothing for an empty title.
func teach(title: String, text: String) -> void:
	_lesson.visible = title != ""
	_lesson_title.text = title
	_lesson_text.text = text


func _build_map(root: Control) -> void:
	_map.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_map.size = Vector2(960, 960)
	_map.position += Vector2(-480, -480)
	_map.texture = ImageTexture.create_from_image(landscape.world.map_image())
	_map.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/map.gdshader")
	_explored_texture = ImageTexture.create_from_image(explored)
	material.set_shader_parameter("explored", _explored_texture)
	_map.material = material
	_map.visible = false
	_marker.polygon = PackedVector2Array([Vector2(0, -11), Vector2(7, 8), Vector2(0, 4), Vector2(-7, 8)])
	_marker.color = Color(0.85, 0.2, 0.12)
	_map.add_child(_marker)
	root.add_child(_map)


func say(text: String) -> void:
	_message.text = text
	_message_time = 4.5


## Opens a store beside the bag; with an empty one, the bag alone.
func open_store(place: Dictionary) -> void:
	open_bag(true)
	_store = place
	_fill_bag()


func open_bag(open: bool) -> void:
	_store = {}
	bag_open = open
	_panel.visible = open
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED
	if open:
		_fill_bag()


func open_map(open: bool) -> void:
	map_open = open
	_map.visible = open
	if open:
		_explored_texture.update(explored)


func _fill_bag() -> void:
	for list in [_bag_list, _made_list]:
		for child in list.get_children():
			child.queue_free()
	var title := _label(22)
	title.text = "Bag — %.1f kg" % player.weight()
	_bag_list.add_child(title)
	if not _store.is_empty():
		_fill_store()
		return
	for key: String in player.bag:
		var item: Dictionary = Items.ALL[key]
		var text := "%d × %s" % [player.bag[key], item.name]
		if item.has("food"):
			var button := Button.new()
			button.text = text + "  — eat"
			button.alignment = HORIZONTAL_ALIGNMENT_LEFT
			button.pressed.connect(func() -> void:
				player.eat(key)
				_fill_bag())
			_bag_list.add_child(button)
		else:
			var label := _label(17)
			label.text = text
			_bag_list.add_child(label)
	var head := _label(22)
	head.text = "Make"
	_made_list.add_child(head)
	var tip := _label(15)
	tip.text = "Shelters, fires, storage and workshops: close the bag and press B."
	_made_list.add_child(tip)
	for recipe: Dictionary in Items.RECIPES:
		if recipe.get("place", "") == "land":
			continue
		var problem := crafting.can_make(recipe)
		var button := Button.new()
		button.text = "%s   —   %s%s" % [recipe.name, Items.describe(recipe), "" if problem == "" else "\n" + problem]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.disabled = problem != ""
		button.pressed.connect(func() -> void:
			crafting.make(recipe)
			if recipe.has("place"):
				open_bag(false)
			else:
				_fill_bag())
		_made_list.add_child(button)


## The bag on the left, the store on the right; a click moves a kind of thing over.
func _fill_store() -> void:
	var what: Dictionary = Furniture.ALL[_store.kind]
	var store: Dictionary = _store.store
	var inside := 0.0
	for key: String in store:
		inside += Items.ALL[key].mass * store[key]
	var head := _label(22)
	head.text = "%s — %.1f of %.0f kg" % [what.name, inside, what.holds]
	_made_list.add_child(head)
	for key: String in player.bag:
		var fits := floori((what.holds - inside + 0.001) / Items.ALL[key].mass)
		var allowed: bool = key in what.get("only", [key])
		_move_button(_bag_list, "%d × %s   →" % [player.bag[key], Items.ALL[key].name], not allowed or fits < 1, func() -> void:
			var count := mini(player.bag[key], fits)
			store[key] = store.get(key, 0) + count
			player.gain(key, -count))
	for key: String in store:
		_move_button(_made_list, "←   %d × %s" % [store[key], Items.ALL[key].name], false, func() -> void:
			player.gain(key, store[key])
			store.erase(key))


func _move_button(list: VBoxContainer, text: String, off: bool, act: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.disabled = off
	button.pressed.connect(func() -> void:
		act.call()
		_fill_bag())
	list.add_child(button)


func _explore() -> void:
	var at := Vector2(player.position.x, player.position.z) / 16384.0 * 128.0 + Vector2(64, 64)
	# From a height one sees farther.
	var reach := 5.0 + clampf(player.position.y / 60.0, 0.0, 9.0)
	for j in range(maxi(int(at.y - reach), 0), mini(int(at.y + reach) + 1, 128)):
		for i in range(maxi(int(at.x - reach), 0), mini(int(at.x + reach) + 1, 128)):
			var share := 1.0 - smoothstep(reach * 0.6, reach, at.distance_to(Vector2(i + 0.5, j + 0.5)))
			if share > explored.get_pixel(i, j).r:
				explored.set_pixel(i, j, Color(share, share, share))


func advance(delta: float) -> void:
	for key: String in _gauges:
		_gauges[key].value = player.get(key)
	_message_time -= delta
	_message.modulate.a = clampf(_message_time, 0.0, 1.0)
	_bar.visible = builder.active and not bag_open and not map_open
	if _bar.visible:
		var words := builder.words()
		for k in words.size():
			_bar_lines[k].text = words[k]
	var owned: Array[String] = []
	for k in Player.TOOLS.size():
		if player.has(Player.TOOLS[k]):
			var name: String = Items.ALL[Player.TOOLS[k]].name
			owned.append("[%d] %s" % [k + 1, name if player.held() != Player.TOOLS[k] else "▸" + name + "◂"])
	_tools.text = "   ".join(owned)
	_tools.visible = not builder.active
	var offer := {} if builder.active else player.offer()
	var action := "[E]  " if offer.has("act") else ""
	_hint.text = "" if bag_open or map_open or offer.is_empty() else action + offer.text
	var here: Dictionary = sky.here
	var clock := fposmod(sky.hours, 24.0)
	var words := "Fair" if here.cover < 0.3 else "Scattered clouds" if here.cover < 0.6 else "Overcast"
	if here.rain > 0.15:
		words = "Heavy rain" if here.rain > 6.0 else "Rain"
	if here.fog > 0.4:
		words = "Fog"
	_air.text = "Day %d, %02d:%02d\n%s\n%.0f °C, feels like %.0f °C\nWind %.0f m/s from %s\n%.0f hPa" % [
		int(sky.hours / 24.0) + 1, int(clock), int(fposmod(clock * 60.0, 60.0)), words,
		here.temperature - EmbrumeWorld.lapse() * maxf(player.position.y, 0.0), player.felt, sky.wind.length(), _compass(here.bearing), here.pressure]
	var boat := player.boat
	if boat:
		var kind: Dictionary = Boat.KINDS[boat.kind]
		_boat.text = "%s\n%.1f knots" % [kind.name, boat.speed_knots()]
		if kind.sail > 0.0:
			_boat.text += "\nSail %d %%  [R hoist, F lower]\nWind at %d° from the bow" % [roundi(boat.sail * 100.0), roundi(boat.wind_angle())]
		if boat.bilge > 5.0:
			_boat.text += "\nWater in the hull: %d kg" % roundi(boat.bilge)
	else:
		_boat.text = ""
	_dial.queue_redraw()
	_explore()
	if map_open:
		_marker.position = (Vector2(player.position.x, player.position.z) / 16384.0 + Vector2(0.5, 0.5)) * _map.size
		_marker.rotation = -player.camera.global_rotation.y


func _compass(bearing: float) -> String:
	return ["N", "NE", "E", "SE", "S", "SW", "W", "NW"][int(fposmod(bearing + 22.5, 360.0) / 45.0)]
