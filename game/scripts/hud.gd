## Everything drawn over the picture: gauges, wind and compass, the bag, the map.
class_name Hud
extends CanvasLayer

const INK := Color(0.95, 0.94, 0.90)
## Colour of the current on the compass.
const STREAM := Color(0.45, 0.90, 0.70)
const SHADE := Color(0.05, 0.07, 0.08, 0.62)
## Seconds that the health of an animal stays in view after a blow.
const FOE_SHOWN := 8.0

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
## What `gauges` hid.
var _set_aside: Array[Control] = []
## What the castaway says.
var _speech := Label.new()
var _air := Label.new()
var _boat := Label.new()
var bag := Bag.new()
var _map := TextureRect.new()
var _marker := Polygon2D.new()
var _explored_texture: ImageTexture
var _dial := Control.new()
var builder: Builder
var fallen: Fallen
var stations: Stations
## Marks on the map: where bundles lie.
var _marks := Control.new()
var _wounds := ColorRect.new()
## The last place that the castaway could tell on the map.
var _known := Vector3.INF
## What helps or ails the castaway.
var _state := Label.new()
var _bar := PanelContainer.new()
var _foe := VBoxContainer.new()
var _foe_name: Label
var _foe_bar := ProgressBar.new()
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
	explored = Image.create(256, 128, false, Image.FORMAT_L8)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_build_gauges(root)
	_build_texts(root)
	_build_foe(root)
	bag.setup(who, craft)
	# Right of the lesson and the gauges, under the line that tells what was made.
	bag.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	bag.position += Vector2(200, 65)
	root.add_child(bag)
	_build_map(root)
	_build_bar(root)
	_build_lesson(root)
	player.said.connect(say)
	crafting.said.connect(say)
	crafting.opened.connect(open_store)
	crafting.launched.connect(open_bag.bind(false))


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
		if g[0] == "health":
			# What wounds take away is struck out from the right.
			_wounds.color = Color(0.20, 0.03, 0.03, 0.85)
			_wounds.mouse_filter = Control.MOUSE_FILTER_IGNORE
			bar.add_child(_wounds)
		_gauges[g[0]] = bar


## The keys that get a boat under way, while she lies still.
func _boat_keys() -> Array[String]:
	var boat := player.boat
	var sails: bool = Boat.KINDS[boat.kind].sail > 0.0
	if boat.anchor != null:
		return ["[C]  Lift the anchor"]
	if boat.sail > 0.05 or boat.paddle != 0.0 or boat.speed_knots() > 1.5:
		return []
	return ["[R]  Hold to raise the sail", "[W A S D]  Paddle and steer"] if sails else ["[W A S D]  Paddle and steer"]


## The health of the great bear while it is awake, or of the animal last struck.
func _show_foe() -> void:
	var guard := landscape.cave.guard
	var foe := player.fighting.foe
	var name := ""
	var share := 0.0
	if landscape.cave.fighting():
		name = "The great bear"
		share = guard.share()
	elif not foe.is_empty() and Time.get_ticks_msec() - foe.at < FOE_SHOWN * 1000.0:
		name = foe.name
		share = maxf(foe.one.health / foe.full, 0.0)
	_foe.visible = name != "" and not bag_open and not map_open
	_foe_name.text = name
	_foe_bar.value = share * 100.0


func _build_foe(root: Control) -> void:
	_foe.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_foe.position += Vector2(-260, 118)
	_foe.custom_minimum_size.x = 520
	_foe.visible = false
	_foe_name = _label(20)
	_foe_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_foe_bar.custom_minimum_size.y = 12
	_foe_bar.show_percentage = false
	_foe_bar.add_theme_stylebox_override("fill", _style(Color(0.74, 0.25, 0.21)))
	_foe_bar.add_theme_stylebox_override("background", _style(SHADE))
	_foe.add_child(_foe_name)
	_foe.add_child(_foe_bar)
	root.add_child(_foe)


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
	_message.position += Vector2(-400, 165)
	_message.custom_minimum_size.x = 800
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_message)
	_speech = _label(24)
	_speech.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_speech.position += Vector2(-380, -190)
	_speech.custom_minimum_size.x = 760
	_speech.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_speech.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_speech)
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
	_arrow(to, long, color)
	var stream := _stream()
	if absf(stream) > 0.1:
		var along := Vector2(signf(stream), 0).rotated(turn)
		var reach := clampf(8.0 + absf(stream) * 4.0, 8.0, 20.0)
		for k: float in [-3.0, 3.0]:
			var beside := Vector2(-along.y, along.x) * k
			_dial.draw_line(beside - along * reach, beside + along * reach, STREAM, 1.5, true)
		_arrow(along, reach, STREAM)


func _arrow(to: Vector2, long: float, color: Color) -> void:
	var side := Vector2(-to.y, to.x)
	_dial.draw_colored_polygon(PackedVector2Array([to * (long + 6), to * long + side * 5, to * long - side * 5]), color)


## Current that carries the player, towards the east; 0 on land.
func _stream() -> float:
	return landscape.current(player.position).x if player.boat or player.swimming else 0.0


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
	_state = _label(15)
	_state.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_state.position = Vector2(28, -304)
	_state.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.add_child(_state)
	_tools = _label(15)
	_tools.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_tools.position = Vector2(28, -276)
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
	_map.size = Vector2(1840, 920)
	_map.position += Vector2(-920, -460)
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
	_marks.draw.connect(_draw_marks)
	_map.add_child(_marks)
	_map.add_child(_marker)
	root.add_child(_map)


## What helps or ails the castaway now, in some words each.
func _states() -> Array[String]:
	var out: Array[String] = []
	if player.fighting.wounds > 5.0:
		out.append("Wounded" + ("   [4] bandage" if player.has("bandage") else "   [4] salve" if player.has("salve") else ""))
	if player.heat > 35.0:
		out.append("Hot, %d %%" % roundi(player.heat))
	if player.heart > 0.0:
		out.append("Heartened, %d min" % ceili(player.heart / 60.0))
	return out


## Where a place of the world is on the map.
func on_map(at: Vector3) -> Vector2:
	return _share(at) * _map.size


## Stations seen, boats with a pennant, the place that the stone table told of, and a small cairn with its day for every bundle.
func _draw_marks() -> void:
	var font := ThemeDB.fallback_font
	var ink := Color(0.24, 0.12, 0.10)
	var paper := Color(0.95, 0.92, 0.84)
	var signs: Array = []
	for kind: String in stations.all:
		if stations.all[kind].known:
			signs.append([on_map(stations.all[kind].at), Graph.STATIONS[kind].name, ink])
	for boat: Boat in crafting.boats:
		if boat.fits.has("pennant"):
			signs.append([on_map(boat.global_position), Boat.KINDS[boat.kind].name, Color(0.72, 0.08, 0.06)])
	for s: Array in signs:
		var rim := PackedVector2Array([s[0] + Vector2(0, -8), s[0] + Vector2(8, 0), s[0] + Vector2(0, 8), s[0] + Vector2(-8, 0)])
		_marks.draw_colored_polygon(rim, paper)
		_marks.draw_colored_polygon(Transform2D(0.0, Vector2(0.65, 0.65), 0.0, s[0] * 0.35) * rim, s[2])
		_marks.draw_string_outline(font, s[0] + Vector2(12, 5), s[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 5, paper)
		_marks.draw_string(font, s[0] + Vector2(12, 5), s[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, s[2])
	if landscape.cave.clue != null:
		var there := on_map(landscape.cave.clue)
		_marks.draw_arc(there, 17.0, 0, TAU, 40, Color(0.95, 0.92, 0.84), 5.0, true)
		_marks.draw_arc(there, 17.0, 0, TAU, 40, Color(0.72, 0.16, 0.10), 2.5, true)
		_marks.draw_string_outline(font, there + Vector2(-7, 9), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 27, 7, Color(0.95, 0.92, 0.84))
		_marks.draw_string(font, there + Vector2(-7, 9), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 27, Color(0.72, 0.16, 0.10))
	for m in fallen.markers:
		var at := on_map(m.at)
		for stone: Array in [[Vector2(-5, 3), 4.5], [Vector2(5, 3), 4.5], [Vector2(0, -3), 4.0]]:
			_marks.draw_circle(at + stone[0], stone[1] + 1.5, Color(0.95, 0.92, 0.84))
		for stone: Array in [[Vector2(-5, 3), 4.5], [Vector2(5, 3), 4.5], [Vector2(0, -3), 4.0]]:
			_marks.draw_circle(at + stone[0], stone[1], Color(0.24, 0.20, 0.18))
		_marks.draw_line(at + Vector2(0, -5), at + Vector2(0, -19), Color(0.24, 0.20, 0.18), 1.5, true)
		_marks.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -19), at + Vector2(10, -16), at + Vector2(0, -12)]), Color(0.72, 0.16, 0.10))
		_marks.draw_string_outline(font, at + Vector2(13, 6), "Day %d" % m.day, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 5, Color(0.95, 0.92, 0.84))
		_marks.draw_string(font, at + Vector2(13, 6), "Day %d" % m.day, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.24, 0.12, 0.10))


func say(text: String) -> void:
	_message.text = text
	_message_time = 4.5


## Shows what the castaway says, until it is called with nothing.
func speak(text: String) -> void:
	_speech.text = text


## Shows or hides all but the words.
func gauges(shown: bool) -> void:
	if shown:
		for part in _set_aside:
			part.visible = true
		_set_aside.clear()
		return
	for part: Control in _speech.get_parent().get_children():
		if part != _speech and part.visible:
			part.visible = false
			_set_aside.append(part)


## Opens a store beside the bag, or the recipes of a workshop, whose kind is `work`.
func open_store(place: Dictionary) -> void:
	open_bag(true, place)


func open_bag(open: bool, store := {}) -> void:
	bag_open = open
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED
	if open:
		bag.open(store)
	else:
		bag.visible = false


func open_map(open: bool) -> void:
	map_open = open
	_map.visible = open
	if open:
		_explored_texture.update(explored)


## Where the player is on the chart, from its north-west corner to `(1, 1)`.
func _share(at: Vector3) -> Vector2:
	return Vector2(EmbrumeWorld.wrap(at.x), at.z) / EmbrumeWorld.size() + Vector2(0.5, 0.5)


func _explore() -> void:
	var at := _share(player.position) * Vector2(256, 128)
	# From a height one sees farther.
	var reach := 5.0 + clampf(player.position.y / 60.0, 0.0, 9.0)
	for j in range(maxi(int(at.y - reach), 0), mini(int(at.y + reach) + 1, 128)):
		for i in range(int(at.x - reach), int(at.x + reach) + 1):
			var share := 1.0 - smoothstep(reach * 0.6, reach, at.distance_to(Vector2(i + 0.5, j + 0.5)))
			# The chart goes around the world.
			var column := posmod(i, 256)
			if share > explored.get_pixel(column, j).r:
				explored.set_pixel(column, j, Color(share, share, share))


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
		if player.owns(Player.TOOLS[k]):
			var name: String = Items.ALL[("bronze_" if player.bronze(Player.TOOLS[k]) else "") + Player.TOOLS[k]].name
			owned.append("[%d] %s" % [k + 1, name if player.held() != Player.TOOLS[k] else "▸" + name + "◂"])
	_tools.text = "   ".join(owned)
	_tools.visible = not builder.active
	var offer := {} if builder.active else player.offer()
	var action := "[E]  " if offer.has("act") else ""
	var mend := Mending.offer(player)
	var hints: Array[String] = []
	if not offer.is_empty():
		hints.append(action + offer.text)
	if player.boat:
		hints.append_array(_boat_keys())
	if not mend.is_empty():
		hints.append(("[G]  " if mend.has("act") else "") + mend.text)
	_hint.text = "" if bag_open or map_open else "\n".join(hints)
	var here: Dictionary = sky.here
	var clock := fposmod(sky.hours, 24.0)
	var words := "Fair" if here.cover < 0.3 else "Scattered clouds" if here.cover < 0.6 else "Overcast"
	if here.rain > 0.15:
		words = "Heavy rain" if here.rain > 6.0 else "Rain"
	if here.fog > 0.4:
		words = "Fog"
	if sky.wind.length() > Storm.RISING:
		words = "Storm" if sky.wind.length() > 18.0 else "Gale"
	_air.text = "Day %d, %02d:%02d\n%s\n%.0f °C, feels like %.0f °C\nWind %.0f m/s from %s\n%.0f hPa" % [
		int(sky.hours / 24.0) + 1, int(clock), int(fposmod(clock * 60.0, 60.0)), words,
		here.temperature - EmbrumeWorld.lapse() * maxf(player.position.y, 0.0), player.felt, sky.wind.length(), _compass(here.bearing), here.pressure]
	var boat := player.boat
	if boat:
		var kind: Dictionary = Boat.KINDS[boat.kind]
		_boat.text = "%s\n%.1f knots" % [kind.name, boat.speed_knots()]
		if kind.sail > 0.0:
			_boat.text += "\nSail %d %%  [R hoist, F lower]\nWind at %d° from the bow" % [roundi(boat.sail * 100.0), roundi(boat.wind_angle())]
		var stream := _stream()
		if absf(stream) > 0.1:
			_boat.text += "\nCurrent %.1f knots to the %s" % [absf(stream) * 1.944, "east" if stream > 0.0 else "west"]
		if boat.bilge > 5.0:
			_boat.text += "\nWater in the hull: %d kg" % roundi(boat.bilge)
		if boat.hull > 0.05:
			_boat.text += "\nHull %d %% damaged" % roundi(boat.hull * 100.0)
		if boat.tear > 0.05:
			_boat.text += "\nSail %d %% torn" % roundi(boat.tear * 100.0)
		if boat.anchor != null:
			_boat.text += "\nAt anchor  [C lift it]"
		elif boat.stone or player.has("anchor"):
			_boat.text += "\n[C cast the anchor]"
	else:
		_boat.text = ""
	var room: Vector2 = _gauges.health.size
	_wounds.size = Vector2(room.x * player.fighting.wounds / 100.0, room.y)
	_wounds.position = Vector2(room.x - _wounds.size.x, 0)
	_state.text = "   ".join(_states())
	_dial.queue_redraw()
	if here.fog < 0.55 or _known == Vector3.INF:
		_explore()
		_known = player.position
	_show_foe()
	if map_open:
		# In a thick fog one knows only where one was before it.
		_marker.modulate.a = 1.0 if here.fog < 0.55 else 0.45
		_marker.position = on_map(_known)
		_marks.queue_redraw()
		_marker.rotation = -player.camera.global_rotation.y


func _compass(bearing: float) -> String:
	return ["N", "NE", "E", "SE", "S", "SW", "W", "NW"][int(fposmod(bearing + 22.5, 360.0) / 45.0)]
