## The moment after a death: the picture comes back out of the dark, with what is to be known.
class_name Passing
extends CanvasLayer

const DARK := 1.6
const LONG := 5.5

var _dark := ColorRect.new()
var _text := Label.new()
var _time := 0.0


func setup(how: String, where: String) -> void:
	layer = 5
	_dark.color = Color.BLACK
	_dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dark)
	_text.text = "%s\n\n%s" % [how, where]
	_text.set_anchors_preset(Control.PRESET_FULL_RECT)
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.add_theme_font_size_override("font_size", 25)
	_text.add_theme_color_override("font_color", Hud.INK)
	_text.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	add_child(_text)


func _process(delta: float) -> void:
	_time += delta
	_dark.color.a = 1.0 - smoothstep(DARK, LONG - 1.5, _time)
	_text.modulate.a = 1.0 - smoothstep(LONG - 1.2, LONG, _time)
	if _time > LONG:
		queue_free()
