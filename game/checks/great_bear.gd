## Shows the great bear on open ground before the castaway: every move with its warning, and the end.
##
## Run with `-- --new --script=res://checks/great_bear.gd`; `--pictures=FOLDER` keeps its film,
## `--turns=N` plays the moves N times. Nothing here is part of the game's world.
extends "res://checks/play.gd"

## Pictures per second of the film.
const RATE := 30.0
## The order of the moves; a charge ends where the castaway stands.
const MOVES := ["walk", "roar", "ready", "charge", "swipe", "slam", "stagger", "dead"]
## Least time in seconds to see a blow coming.
const WARNING := 0.5

var _bear: Bear
var _lens: Camera3D
var _at := Vector3.ZERO
var _yaw := 0.0
var _number := 0
var _turns := 1


func _init() -> void:
	called = "great bear"
	parts = ["warnings", "moves"]


func run(main: Node) -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--turns="):
			_turns = int(argument.trim_prefix("--turns="))
	await super(main)


## Every blow is seen coming, and black bears are quicker than this one.
func warnings() -> void:
	var slow: float = Bear.ALL.great_bear.slow
	for name: String in ["swipe", "slam"]:
		var first: float = Bear.ACTS[name].hits[0] * slow
		check(first >= WARNING, "%s is seen coming for %.2f s" % [name, first])
	check(Bear.ACTS.ready.time * slow > 1.5, "it scrapes the ground for %.2f s before a charge" % (Bear.ACTS.ready.time * slow))


func moves() -> void:
	game.hud.visible = false
	game.sky.hours = 10.0
	game.sky.speed = 0.0
	game.landscape.forest.hide()
	var middle := clearing(26.0)
	_lens = Camera3D.new()
	game.add_child(_lens)
	_lens.fov = 45.0
	_lens.attributes = game.camera.attributes
	game.player.camera = Camera3D.new()
	game.add_child(game.player.camera)
	_lens.make_current()
	game.camera.current = false
	for turn in _turns:
		stand(middle + Vector3(0, 0, 9))
		_bear = Bear.new()
		game.add_child(_bear)
		_bear.setup("great_bear", game.world)
		_place(middle + Vector3(-3, 0, -16))
		_yaw = PI
		_bear.mover.settle(_at, _yaw)
		await wait(1.0)
		for move: String in MOVES:
			await _show(move)
		_bear.queue_free()


func _place(at: Vector3) -> void:
	_at = Vector3(at.x, game.world.height(at.x, at.z), at.z)


func _show(move: String) -> void:
	var acts := Bear.ACTS.has(move)
	var seconds := 4.5
	if acts:
		_bear.perform(move)
		seconds = Bear.ACTS[move].time * Bear.ALL.great_bear.slow + 0.4
	var speed := 0.0
	var struck := 0.0
	for n in int(seconds * RATE):
		var to: Vector3 = game.player.position - _at
		var far := Vector2(to.x, to.z).length()
		if move != "dead":
			_yaw = lerp_angle(_yaw, atan2(-to.x, -to.z), 0.06)
		var goal := 0.0
		if move == "walk":
			goal = 1.6 if far > 17.0 else 0.0
		elif move == "charge":
			goal = 9.0 if far > 7.5 else 0.0
			if far < 4.2 or n > 30 and speed < 0.2:
				break
		speed = move_toward(speed, goal, (7.0 if goal > speed else 14.0) / RATE)
		_place(_at + Vector3(-sin(_yaw), 0, -cos(_yaw)) * speed / RATE)
		struck += float(_bear.hits())
		_bear.comb(6.0)
		_bear.pose(1.0 / RATE, _at, _yaw, "dead" if move == "dead" else "attack" if move != "walk" else "alert")
		look_at_point(_at + Vector3(0, 1.3, 0))
		# From the side of the sun, wide enough for both.
		var side := signf(game.sky.sun.global_basis.z.x)
		var half: Vector3 = _at.lerp(game.player.position, 0.35)
		_lens.global_position = half + Vector3(side * maxf(8.0, far * 0.9), 2.4, 1.0)
		_lens.look_at(half + Vector3(0, 1.5, 0))
		game.camera.global_transform = _lens.global_transform
		await RenderingServer.frame_post_draw
		if folder != "":
			get_viewport().get_texture().get_image().save_jpg("%s/great_bear_%04d.jpg" % [folder, _number], 0.85)
			_number += 1
	if acts and Bear.ACTS[move].has("hits"):
		check(struck > 0.0, "the blow of the %s lands" % move)
	if move == "charge":
		check(Vector2(_at.x, _at.z).distance_to(Vector2(game.player.position.x, game.player.position.z)) < 7.5, "the charge comes up to the castaway")
	if move == "dead":
		check(_bear.mover.fallen >= 1.0, "and it falls")
