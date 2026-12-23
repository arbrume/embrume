## Notes on the picture: F8 stops the game, the mouse draws on what is wrong, a line says why.
class_name Annotate
extends CanvasLayer

signal noted(note: Dictionary)

const RED := Color(1.0, 0.16, 0.10)

var game: Node

var _picture := TextureRect.new()
var _sheet := Control.new()
var _bar := PanelContainer.new()
var _text := LineEdit.new()
var _image: Image
var _strokes: Array[PackedVector2Array] = []
var _was_paused := false
var _was_mouse := Input.MOUSE_MODE_VISIBLE
var _busy := false


func setup(main: Node) -> void:
	game = main
	layer = 20
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	for control: Control in [_picture, _sheet]:
		control.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(control)
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.gui_input.connect(_draw_on)
	_sheet.draw.connect(func() -> void:
		for s in _strokes:
			if s.size() > 1:
				_sheet.draw_polyline(s, RED, 4.0, true)
			else:
				_sheet.draw_arc(s[0], 14.0, 0.0, TAU, 32, RED, 4.0, true))
	_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE, 24)
	_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_bar)
	var column := VBoxContainer.new()
	_bar.add_child(column)
	var help := Label.new()
	help.text = "Draw on what is wrong and say what it is.   Enter: send   Escape: drop   Right click: undo"
	column.add_child(help)
	_text.placeholder_text = "What is wrong?"
	_text.add_theme_font_size_override("font_size", 24)
	_text.context_menu_enabled = false
	_text.text_submitted.connect(func(_t: String) -> void: _send())
	column.add_child(_text)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if not visible and event.physical_keycode == KEY_F8:
			get_viewport().set_input_as_handled()
			open()
		elif visible and event.physical_keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			close()


func open() -> void:
	if _busy or visible:
		return
	_busy = true
	_was_paused = get_tree().paused
	_was_mouse = Input.mouse_mode
	get_tree().paused = true
	await RenderingServer.frame_post_draw
	_image = get_viewport().get_texture().get_image()
	_picture.texture = ImageTexture.create_from_image(_image)
	_strokes.clear()
	_text.clear()
	_bar.show()
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_text.grab_focus()
	_sheet.queue_redraw()
	_busy = false


func close() -> void:
	if _busy:
		return
	visible = false
	_picture.texture = null
	get_tree().paused = _was_paused
	Input.mouse_mode = _was_mouse


func _draw_on(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_strokes.append(PackedVector2Array([event.position]))
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_strokes.pop_back()
		_text.grab_focus()
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT and not _strokes.is_empty():
		if _strokes[-1][-1].distance_to(event.position) > 3.0:
			_strokes[-1].append(event.position)
	_sheet.queue_redraw()


## Keeps the note in a folder of its own: the picture, the same with the marks, a save, the facts.
func _send() -> void:
	if _busy:
		return
	_busy = true
	_bar.hide()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var marked := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(Live.NOTES)
	var number := 1
	for folder in DirAccess.get_directories_at(Live.NOTES):
		number = maxi(number, int(folder) + 1)
	var folder := "%s/%04d" % [Live.NOTES, number]
	DirAccess.make_dir_absolute(folder)
	_image.save_png(folder + "/picture.png")
	marked.save_png(folder + "/marked.png")
	if game.player.body:
		var path := Saving.path
		Saving.path = folder + "/save.json"
		Saving.write(game)
		Saving.path = path
	var note := {
		number = number, text = _text.text, at = Time.get_datetime_string_from_system(), folder = ProjectSettings.globalize_path(folder),
		marks = _marks(), state = Sight.state(game),
	}
	var file := FileAccess.open(folder + "/note.new", FileAccess.WRITE)
	file.store_string(JSON.stringify(note, "\t"))
	file.close()
	DirAccess.rename_absolute(folder + "/note.new", folder + "/note.json")
	_busy = false
	close()
	noted.emit(note)
	game.hud.say("Note %d is kept." % number)


## Each stroke: its box in pixels of the picture, and what its middle, its ends and its box show.
func _marks() -> Array:
	var scale := Vector2(_image.get_size()) / _sheet.size
	var out := []
	for s in _strokes if not _strokes.is_empty() else [PackedVector2Array([_sheet.size * 0.5])] as Array[PackedVector2Array]:
		var box := Rect2(s[0], Vector2.ZERO)
		for p in s:
			box = box.expand(p)
		var points := {middle = box.get_center()}
		if s.size() > 1:
			points.start = s[0]
			points.end = s[-1]
		var sees := {}
		for called: String in points:
			sees[called] = Sight.at(game, points[called])
		out.append({
			drawn = not _strokes.is_empty(), box = [box.position.x * scale.x, box.position.y * scale.y, box.size.x * scale.x, box.size.y * scale.y], sees = sees,
		})
	return out
