## The man and the woman stand on the beach, and the player picks one: at the start of a game,
## or later from the pause menu.
class_name Choice
extends CanvasLayer

signal chosen(who: String)

## Whether the tutorial is asked for.
var lessons := false

var _stage := Node3D.new()
var _camera: Camera3D
var _angle := 65.0


## Stands the two at a place and films them from the side of the sun.
func setup(landscape: Landscape, at: Vector3, sun: Vector3, camera: Camera3D, first := false) -> void:
	add_child(_stage)
	var toward := Vector3(sun.x, 0, sun.z).normalized().rotated(Vector3.UP, 0.5)
	var side := Vector3.UP.cross(toward)
	for k in 2:
		var body := Character.new()
		_stage.add_child(body)
		body.setup(Character.PEOPLE[k])
		var foot := at + side * (k - 0.5) * 1.5
		foot.y = landscape.world.height(foot.x, foot.z)
		body.position = foot
		body.rotation.y = atan2(-toward.x, -toward.z) - (k - 0.5) * 0.5
	var eye := at + toward * 4.2
	eye.y = maxf(landscape.world.height(eye.x, eye.z), 0.0) + 1.4
	camera.look_at_from_position(eye, at + Vector3(0, 0.85, 0))
	_camera = camera
	_angle = camera.fov
	camera.fov = 38.0
	_build(first)


func _exit_tree() -> void:
	_camera.fov = _angle


func _build(first: bool) -> void:
	var title := _words("Who washes ashore?", 38)
	title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	title.offset_top = 60
	add_child(title)
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	row.offset_top = -130
	row.offset_bottom = -70
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 300)
	add_child(row)
	for who in Character.PEOPLE:
		var button := Button.new()
		button.text = who.capitalize()
		button.custom_minimum_size = Vector2(250, 58)
		button.add_theme_font_size_override("font_size", 25)
		button.pressed.connect(chosen.emit.bind(who))
		row.add_child(button)
		if row.get_child_count() == 1:
			button.grab_focus()
	if first:
		var ask := CheckButton.new()
		ask.text = "Teach me the basics, up to the first night"
		ask.add_theme_font_size_override("font_size", 20)
		ask.toggled.connect(func(on: bool) -> void: lessons = on)
		var holder := CenterContainer.new()
		holder.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		holder.offset_top = -62
		holder.offset_bottom = -14
		holder.add_child(ask)
		add_child(holder)


func _words(text: String, size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	return label
