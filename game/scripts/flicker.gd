## The unsteady light of a fire.
extends OmniLight3D

var _time := randf() * 10.0


func _process(delta: float) -> void:
	_time += delta
	light_energy = 3.0 + 0.5 * sin(_time * 11.0) + 0.4 * sin(_time * 17.3 + 1.0) + 0.3 * sin(_time * 29.0)
