## Going to bed: the castaway lies on the straw, the eyes close, the night passes, they get up.
class_name Resting
extends CanvasLayer

## The eyes are closed: the night may pass.
signal asleep
signal up

## Seconds from lying down to closed eyes, and to open ones again.
const SHUT := 4.2
const OPEN := 6.8

var _player: Player
var _dark := ColorRect.new()
var _time := 0.0
var _slept := false
var _rises := false


func setup(player: Player, bed: Transform3D) -> void:
	_player = player
	_player.velocity = Vector3.ZERO
	# Comes to lie on the back, the head at the pillow.
	_player.lying = bed.orthonormalized() * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0.34, -0.07))
	_player.body.act("lie")
	_player.body.carry(false)
	_dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dark.color = Color(0, 0, 0, 0)
	_dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dark)


func _process(delta: float) -> void:
	_time += delta
	_dark.color.a = smoothstep(SHUT - 1.6, SHUT, _time) * (1.0 - smoothstep(OPEN - 1.6, OPEN, _time))
	if _time >= SHUT and not _slept:
		_slept = true
		asleep.emit()
		_player.lying = null
		_player.body.keep("")
		_player.body.carry(true)
	if _time >= OPEN - 1.8 and not _rises:
		_rises = true
		_player.body.act("get_up")
	if _time >= OPEN:
		set_process(false)
		up.emit()
