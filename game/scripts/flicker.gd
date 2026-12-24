## The unsteady light of a fire.
extends OmniLight3D

var power := 3.0

var _time := randf() * 10.0


func _process(delta: float) -> void:
	_time += delta
	light_energy = power * (1.0 + 0.17 * sin(_time * 11.0) + 0.13 * sin(_time * 17.3 + 1.0) + 0.1 * sin(_time * 29.0))
