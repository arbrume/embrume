## The pause menu and its settings, kept in `user://settings.cfg`.
class_name Menu
extends CanvasLayer

signal save_asked
signal quit_asked
signal choice_asked
signal restart_asked
signal lessons_asked

const PATH := "user://settings.cfg"

## Reach of the forests, scale of the picture, loudness of all and of the music, speed of the
## mouse, full screen, and the castaway seen from behind.
var values := {quality = 1.0, scale = 1.0, volume = 0.8, music = 0.8, mouse = 1.0, fullscreen = false, third = true}

var _landscape: Landscape
var _third := CheckButton.new()
var _restart: Button
## Whether the tutorial runs, for the words of its button.
var _lessons: Button


func setup(landscape: Landscape) -> void:
	_landscape = landscape
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	var file := ConfigFile.new()
	if file.load(PATH) == OK:
		for key: String in values:
			values[key] = file.get_value("settings", key, values[key])
	_build()
	_apply()


func open(shown: bool) -> void:
	visible = shown
	_restart.text = "Restart"
	get_tree().paused = shown
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if shown else Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		open(false)


## Goes from the view from behind to that of the eyes, and back.
func change_view() -> void:
	_third.button_pressed = not _third.button_pressed


func _build() -> void:
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.04, 0.05, 0.55)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 440
	column.add_theme_constant_override("separation", 12)
	center.add_child(column)
	var title := Label.new()
	title.text = "Embrume"
	title.add_theme_font_size_override("font_size", 44)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	_slider(column, "quality", "Reach of the forests", 0.4, 1.6)
	_slider(column, "scale", "Resolution", 0.5, 1.0)
	_slider(column, "volume", "Volume", 0.0, 1.0)
	_slider(column, "music", "Music", 0.0, 1.0)
	_slider(column, "mouse", "Mouse speed", 0.3, 2.5)
	var full := CheckButton.new()
	full.text = "Full screen"
	full.button_pressed = values.fullscreen
	full.toggled.connect(func(on: bool) -> void: _change("fullscreen", on))
	column.add_child(full)
	_third.text = "Seen from behind"
	_third.button_pressed = values.third
	_third.toggled.connect(func(on: bool) -> void: _change("third", on))
	column.add_child(_third)
	_button(column, "Back to the game", open.bind(false))
	_button(column, "Change castaway", choice_asked.emit)
	_lessons = _button(column, "Tutorial", lessons_asked.emit)
	_restart = _button(column, "Restart", _ask_restart)
	_button(column, "Save", save_asked.emit)
	_button(column, "Save and quit", quit_asked.emit)


func _slider(column: Control, key: String, text: String, low: float, high: float) -> void:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = text
	label.custom_minimum_size.x = 190
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = 0.05
	slider.value = values[key]
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value_changed.connect(func(v: float) -> void: _change(key, v))
	row.add_child(label)
	row.add_child(slider)
	column.add_child(row)


## The first click asks, the second one restarts.
func _ask_restart() -> void:
	if _restart.text == "Restart":
		_restart.text = "Leave this castaway and begin again?"
	else:
		restart_asked.emit()


func _button(column: Control, text: String, act: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(act)
	column.add_child(button)
	return button


func _change(key: String, value: Variant) -> void:
	values[key] = value
	_apply()
	var file := ConfigFile.new()
	for k: String in values:
		file.set_value("settings", k, values[k])
	file.save(PATH)


func _apply() -> void:
	_landscape.forest.quality = values.quality
	# Below full resolution, FSR 2 rebuilds the picture and does the antialiasing too.
	var view := get_viewport()
	view.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2 if values.scale < 0.99 else Viewport.SCALING_3D_MODE_BILINEAR
	view.use_taa = values.scale >= 0.99
	view.scaling_3d_scale = values.scale
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(values.volume, 0.0001)))
	Music.loudness(values.music)
	var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if values.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if values.fullscreen != (DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN):
		DisplayServer.window_set_mode(mode)
