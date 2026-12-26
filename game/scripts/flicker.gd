## The unsteady light of a fire. It lowers the fire with the curve of the world, flames and smoke too.
extends OmniLight3D

var power := 3.0

var _time := randf() * 10.0
var _height := 0.0


func _ready() -> void:
	_height = get_parent().position.y


func _process(delta: float) -> void:
	_time += delta
	get_parent().position.y = _height - Horizon.sinking_at(global_position)
	light_energy = power * (1.0 + 0.17 * sin(_time * 11.0) + 0.13 * sin(_time * 17.3 + 1.0) + 0.1 * sin(_time * 29.0))
