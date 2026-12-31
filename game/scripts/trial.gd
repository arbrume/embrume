## The test mode, `--test`: F9 opens a menu that begins a later chapter of the game or brings some
## weather or another hour, and F10 does the last of these again. It has a saved game of its own.
class_name Trial
extends CanvasLayer

const SAVE := "user://test-save.json"
## What takes the place of the weather. Winds are in m/s, rain in mm an hour, the rest are shares.
const WEATHER := {
	"As it comes": {},
	"Calm and clear": {wind = 1.5, rain = 0.0, cover = 0.15, layer = 0.0, fog = 0.0},
	"Fog": {wind = 1.0, rain = 0.0, cover = 0.5, layer = 0.2, fog = 1.0},
	"Rain": {wind = 7.0, rain = 4.0, cover = 1.0, layer = 1.0, fog = 0.0},
	"Storm now": {wind = 23.0, rain = 9.0, cover = 1.0, layer = 1.0, fog = 0.0},
	"Storm in 2 minutes": {wind = 23.0, rain = 9.0, cover = 1.0, layer = 1.0, fog = 0.0, after = 2.0},
	"Storm in 10 minutes": {wind = 23.0, rain = 9.0, cover = 1.0, layer = 1.0, fog = 0.0, after = 10.0},
}
const HOURS: Array[String] = ["Dawn", "Noon", "Dusk", "Midnight"]

## Whether the game runs in the test mode.
static var on := false
## The chapter that the scene begins with when it loads, and who plays it.
static var chapter := ""
static var who := "man"
## Nothing takes health away.
static var safe := false
## What was picked last, as {sort, name}; notes keep it too.
static var last := {}

var game: Node

var _again := Button.new()
var _about := Label.new()


func setup(main: Node) -> void:
	game = main
	layer = 6
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	DisplayServer.window_set_title("Embrume — test mode")
	_build()


## What was picked last, in words.
static func words() -> String:
	return "" if last.is_empty() else Chapters.ALL[last.name].name if last.sort == "chapter" else last.name


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or (game.live and game.live.annotate.visible):
		return
	if visible and event.physical_keycode in [KEY_F9, KEY_ESCAPE]:
		get_viewport().set_input_as_handled()
		open(false)
	elif event.physical_keycode in [KEY_F9, KEY_F10] and (visible or _free()):
		get_viewport().set_input_as_handled()
		if event.physical_keycode == KEY_F9:
			open(true)
		else:
			again()


## Whether the castaway is up and about, with no other menu open.
func _free() -> bool:
	return game.playing and game._resting == null and not get_tree().paused


## Opens the menu of its own accord, once what is in sight has loaded.
func welcome() -> void:
	await get_tree().create_timer(0.5).timeout
	while not game.landscape.forest.settled():
		await get_tree().process_frame
	if not visible and _free():
		open(true)


func open(shown: bool) -> void:
	if shown:
		game.hud.open_bag(false)
		game.hud.open_map(false)
		_again.text = "Again: %s   (F10)" % words() if not last.is_empty() else "Again   (F10)"
		_again.disabled = last.is_empty()
		_about.text = " "
	visible = shown
	get_tree().paused = shown
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if shown else Input.MOUSE_MODE_CAPTURED


func again() -> void:
	if not last.is_empty():
		pick(last.sort, last.name)


func pick(sort: String, name: String) -> void:
	last = {sort = sort, name = name}
	open(false)
	match sort:
		"chapter":
			begin(name)
		"weather":
			weather(name)
			game.hud.say(name + ".")
		"hour":
			hour(name)
			game.hud.say(name + ".")


## Loads the scene again: the chapter begins in a game that nothing of the present one can reach.
func begin(key: String) -> void:
	chapter = key
	who = game.player.body.who
	game.restarted = true
	get_tree().reload_current_scene()


func weather(name: String) -> void:
	var sky: Sky3D = game.sky
	var want: Dictionary = WEATHER[name].duplicate()
	var after: float = want.get("after", 0.0)
	want.erase("after")
	if want.has("wind"):
		want.wind = (sky.wind.normalized() if sky.wind.length() > 0.1 else Vector2.RIGHT) * want.wind
	sky.forced = want
	# An hour of the game is a minute of play.
	sky.forced_from = sky.hours + after * 60.0 / Sky3D.HOUR if after > 0.0 else -INF
	_settle()


## Goes on to the next hour of that name; fires and storms do not notice the time between.
func hour(name: String) -> void:
	var sky: Sky3D = game.sky
	var latitude: float = game.world.latitude(game.player.position.z).x
	var up := range(0, 96).filter(func(k: int) -> bool: return sky.sun_direction(latitude, k * 0.25).y > 0.03)
	var at: float = {"Dawn": up[0] * 0.25 if not up.is_empty() else 6.0, "Noon": 12.0, "Dusk": up[-1] * 0.25 if not up.is_empty() else 18.0, "Midnight": 0.0}[name]
	var next := floorf(sky.hours / 24.0) * 24.0 + at
	sky.hours = next if next > sky.hours else next + 24.0
	game.crafting.forget()
	_settle()


func _settle() -> void:
	var sky: Sky3D = game.sky
	var at: Vector3 = game.player.position
	game.storm.forget()
	sky.settle(at)
	game.landscape.sea.blow(sky.here.wind, 4000.0)


func _build() -> void:
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.04, 0.05, 0.55)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var sheet := VBoxContainer.new()
	sheet.add_theme_constant_override("separation", 14)
	center.add_child(sheet)
	var title := Label.new()
	title.text = "Test mode"
	title.add_theme_font_size_override("font_size", 36)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sheet.add_child(title)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 28)
	sheet.add_child(columns)
	var chapters := _column(columns, "Chapters")
	for key: String in Chapters.ALL:
		_button(chapters, Chapters.ALL[key].name, pick.bind("chapter", key), Chapters.ALL[key].about + " Leaves the game as it is now.")
	var weathers := _column(columns, "Weather")
	for name: String in WEATHER:
		_button(weathers, name, pick.bind("weather", name), "The weather of this world and hour." if WEATHER[name].is_empty() else "Lasts until you pick another.")
	var others := _column(columns, "Time")
	for name in HOURS:
		_button(others, name, pick.bind("hour", name), "Goes on to the next one.")
	_title(others, "Helpers")
	var harm := CheckButton.new()
	harm.text = "No damage"
	harm.button_pressed = safe
	harm.toggled.connect(func(yes: bool) -> void: safe = yes)
	_tell(harm, "Blows, falls, cold and hunger take no health.")
	others.add_child(harm)
	_about.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sheet.add_child(_about)
	_again.pressed.connect(again)
	sheet.add_child(_again)
	_button(sheet, "Back to the game   (F9)", open.bind(false), "")


func _column(columns: Control, text: String) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 230
	column.add_theme_constant_override("separation", 6)
	columns.add_child(column)
	_title(column, text)
	return column


func _title(column: Control, text: String) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 20)
	column.add_child(label)


func _button(column: Control, text: String, act: Callable, about: String) -> void:
	var button := Button.new()
	button.text = text
	button.pressed.connect(act)
	_tell(button, about)
	column.add_child(button)


## Shows a line about a button while the mouse is on it.
func _tell(button: Control, about: String) -> void:
	button.mouse_entered.connect(func() -> void: _about.text = about if about != "" else " ")
