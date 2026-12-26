## The first moments: the castaway lies on the beach, opens the eyes, looks about and gets up.
class_name Waking
extends CanvasLayer

signal up

## Seconds it takes; any key or click ends it.
const LONG := 21.0
## What the body does meanwhile, and from when on: its shadow is on the sand.
const MOVES := {0.0: "lie_still", 11.0: "sit_up", 16.8: "stand_up"}

var _camera: Camera3D
var _foot := Vector3.ZERO
var _yaw := 0.0
var _body: Character
var _done := -1.0
var _time := 0.0
var _lids: Array[ColorRect] = []


func setup(camera: Camera3D, foot: Vector3, yaw: float, body: Character) -> void:
	# Under the words of the castaway, over the world.
	layer = 0
	_body = body
	_camera = camera
	_foot = foot
	_yaw = yaw
	for k in 2:
		var lid := ColorRect.new()
		lid.color = Color.BLACK
		lid.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(lid)
		_lids.append(lid)
	_look()


## How open the eyes are: two slow blinks, then awake.
static func openness(at: float) -> float:
	var first := smoothstep(2.0, 3.4, at) * (1.0 - smoothstep(4.0, 4.8, at)) * 0.45
	var second := smoothstep(5.4, 7.4, at) * (1.0 - 0.9 * smoothstep(8.6, 8.9, at) * (1.0 - smoothstep(9.0, 9.4, at)))
	return maxf(first, second)


func _process(delta: float) -> void:
	_time += delta
	for from: float in MOVES:
		if _time >= from and _done < from:
			_done = from
			_body.act(MOVES[from])
	_body.global_transform = Transform3D(Basis(Vector3.UP, _yaw), _foot)
	_body.stay(delta)
	_look()
	if _time >= LONG:
		_finish()


func _look() -> void:
	var size := get_viewport().get_visible_rect().size
	var shut := (1.0 - openness(_time)) * size.y * 0.5
	_lids[0].size = Vector2(size.x, shut)
	_lids[1].size = Vector2(size.x, shut + 1.0)
	_lids[1].position.y = size.y - shut
	# On the back with the sky above, then on an elbow, then on the feet.
	var sit := smoothstep(11.0, 14.5, _time)
	var stand := smoothstep(17.0, 20.5, _time)
	var height := lerpf(lerpf(0.28, 0.85, sit), Player.EYES, stand)
	var pitch := lerpf(lerpf(1.25, 0.0, sit), 0.0, stand) + 0.02 * sin(_time * 1.3)
	var turn := lerpf(0.5, -0.45, smoothstep(12.0, 16.5, _time)) * (1.0 - stand)
	var roll := lerpf(0.30, 0.0, sit)
	_camera.global_transform = Transform3D(Basis.from_euler(Vector3(pitch, _yaw + turn, roll)), _foot + Vector3(0, height, 0))


func _input(event: InputEvent) -> void:
	if (event is InputEventKey or event is InputEventMouseButton) and event.pressed and not event.is_echo() and _time > 0.5:
		get_viewport().set_input_as_handled()
		_finish()


func _finish() -> void:
	set_process(false)
	set_process_input(false)
	_body.keep("")
	up.emit()
