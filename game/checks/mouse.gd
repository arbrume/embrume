## Moves and clicks the captured mouse through the window, as the system does, and sees the
## view turn and the axe strike: `-- --new --script=res://checks/mouse.gd`.
extends Node

var game: Node
var failures := 0


func run(main: Node) -> void:
	game = main
	Saving.path = "user://check.json"
	await get_tree().create_timer(0.5).timeout
	# The middle of the window falls on other pixels of the interface at each size.
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080)]:
		get_window().size = size
		await get_tree().process_frame
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		await _turns("in a window of %d by %d" % [size.x, size.y])
	game.menu.open(true)
	await get_tree().process_frame
	var yaw: float = game.player.yaw
	await _move(Vector2(40, 0))
	_check(game.player.yaw == yaw, "the view stays still under the menu")
	game.menu.open(false)
	await _turns("after the menu")
	game.hud.open_bag(true)
	await get_tree().process_frame
	game.hud.open_bag(false)
	await _turns("after the bag")
	game.hud.open_map(true)
	await _turns("under the map")
	game.hud.open_map(false)
	game.player.gain("axe")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	await _send(click)
	_check(game.player._swing > 0.0, "a click strikes with the axe")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	print("mouse: %s" % ("all good" if failures == 0 else "%d failures" % failures))
	get_tree().quit(mini(failures, 1))


func _turns(when: String) -> void:
	var yaw: float = game.player.yaw
	var pitch: float = game.player.pitch
	await _move(Vector2(60, -30))
	_check(game.player.yaw < yaw and game.player.pitch > pitch, "the view turns %s" % when)


func _move(by: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.relative = by
	event.screen_relative = by
	await _send(event)


## A captured pointer stays in the middle of the window: the system reports it there.
func _send(event: InputEventMouse) -> void:
	event.position = Vector2(get_window().size / 2)
	event.global_position = event.position
	Input.parse_input_event(event)
	await get_tree().process_frame
	await get_tree().process_frame


func _check(good: bool, what: String) -> void:
	print("%s  %s" % ["ok  " if good else "FAIL", what])
	failures += int(not good)
