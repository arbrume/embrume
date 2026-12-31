## How the tools are led: where the hands have them while they are carried, raised, swung or thrown.
##
## The body moves as captured (`Character`), but nobody was captured with these tools. So each one
## goes along a path written here, and the arms follow it (`native/motion`, `Wield`).
class_name Wielding
extends RefCounted

## A path: its moments, each [second, place of the right hand from the chest, way of the handle to
## the head of the tool, where on the handle the right hand is from its middle, how far from it the
## left hand is, how much the left hand holds it]. Places and ways are to the right, up and ahead,
## in meters. A path of one moment goes on. The seconds of a blow are those of `Fighting`.
const CARRIED := {
	axe = [[0.0, Vector3(0.27, -0.44, 0.10), Vector3(0.04, -0.22, 1.0), 0.13, 0.0, 0.0]],
	spear = [[0.0, Vector3(0.30, -0.22, 0.24), Vector3(0.04, 1.0, 0.16), -0.05, 0.0, 0.0]],
	rod = [[0.0, Vector3(0.20, -0.02, 0.22), Vector3(0.16, 0.62, -0.78), 0.12, 0.0, 0.0]],
}
const PATHS := {
	axe = {
		chop = [
			[0.00, Vector3(0.22, -0.20, 0.30), Vector3(0.30, 0.80, 0.50), -0.06, -0.18, 1.0],
			[0.17, Vector3(0.30, 0.10, 0.10), Vector3(0.62, 0.60, -0.50), -0.04, -0.20, 1.0],
			[0.31, Vector3(0.04, -0.10, 0.50), Vector3(-0.12, 0.16, 0.98), -0.12, -0.14, 1.0],
			[0.40, Vector3(0.04, -0.11, 0.49), Vector3(-0.16, 0.14, 0.98), -0.12, -0.14, 1.0],
			[0.60, Vector3(0.22, -0.26, 0.30), Vector3(0.10, 0.60, 0.80), -0.06, -0.18, 0.6]],
		strike = [
			[0.00, Vector3(0.24, -0.12, 0.28), Vector3(0.10, 0.90, 0.40), -0.20, 0.0, 0.0],
			[0.21, Vector3(0.27, 0.30, 0.04), Vector3(0.22, 0.72, -0.66), -0.20, 0.0, 0.0],
			[0.29, Vector3(0.25, 0.32, 0.12), Vector3(0.16, 0.95, -0.25), -0.20, 0.0, 0.0],
			[0.40, Vector3(0.05, 0.00, 0.50), Vector3(-0.12, 0.10, 0.99), -0.20, 0.0, 0.0],
			[0.50, Vector3(-0.10, -0.26, 0.42), Vector3(-0.42, -0.50, 0.76), -0.20, 0.0, 0.0],
			[0.62, Vector3(-0.10, -0.28, 0.38), Vector3(-0.45, -0.45, 0.76), -0.20, 0.0, 0.0]],
		guard_axe = [[0.0, Vector3(0.16, -0.10, 0.36), Vector3(-0.42, 0.88, 0.22), -0.02, -0.22, 1.0]],
		parry = [
			[0.00, Vector3(0.16, -0.10, 0.36), Vector3(-0.42, 0.88, 0.22), -0.02, -0.22, 1.0],
			[0.08, Vector3(0.12, 0.02, 0.44), Vector3(-0.66, 0.74, 0.10), -0.02, -0.22, 1.0],
			[0.22, Vector3(0.16, -0.06, 0.26), Vector3(-0.60, 0.78, 0.14), -0.02, -0.22, 1.0],
			[0.50, Vector3(0.16, -0.10, 0.36), Vector3(-0.42, 0.88, 0.22), -0.02, -0.22, 1.0]],
	},
	spear = {
		guard_spear = [[0.0, Vector3(0.14, -0.28, 0.06), Vector3(-0.14, 0.12, 0.98), -0.52, 0.36, 1.0]],
		thrust = [
			[0.00, Vector3(0.14, -0.28, 0.06), Vector3(-0.14, 0.12, 0.98), -0.52, 0.36, 1.0],
			[0.20, Vector3(0.18, -0.24, -0.08), Vector3(-0.12, 0.08, 0.99), -0.52, 0.42, 1.0],
			[0.29, Vector3(0.17, -0.22, 0.02), Vector3(-0.12, 0.06, 0.99), -0.52, 0.36, 1.0],
			[0.40, Vector3(0.06, -0.10, 0.40), Vector3(-0.05, 0.03, 1.00), -0.52, 0.13, 1.0],
			[0.50, Vector3(0.06, -0.11, 0.39), Vector3(-0.05, 0.03, 1.00), -0.52, 0.13, 1.0],
			[0.80, Vector3(0.14, -0.27, 0.08), Vector3(-0.14, 0.12, 0.98), -0.52, 0.34, 1.0]],
		throw = [
			[0.00, Vector3(0.28, 0.02, 0.24), Vector3(0.00, 0.40, 0.92), 0.02, 0.0, 0.0],
			[0.24, Vector3(0.30, 0.24, -0.12), Vector3(-0.04, 0.16, 0.98), 0.02, 0.0, 0.0],
			[0.36, Vector3(0.28, 0.27, 0.00), Vector3(-0.04, 0.12, 0.99), 0.02, 0.0, 0.0],
			[0.48, Vector3(0.14, 0.24, 0.46), Vector3(-0.02, 0.06, 1.00), 0.02, 0.0, 0.0],
			[0.66, Vector3(0.06, -0.08, 0.46), Vector3(0.00, 0.02, 1.00), 0.02, 0.0, 0.0]],
		parry = [
			[0.00, Vector3(0.14, -0.28, 0.06), Vector3(-0.14, 0.12, 0.98), -0.52, 0.36, 1.0],
			[0.10, Vector3(0.20, -0.10, 0.24), Vector3(-0.60, 0.55, 0.58), -0.40, 0.36, 1.0],
			[0.24, Vector3(0.20, -0.14, 0.14), Vector3(-0.55, 0.55, 0.62), -0.40, 0.36, 1.0],
			[0.50, Vector3(0.14, -0.28, 0.06), Vector3(-0.14, 0.12, 0.98), -0.52, 0.36, 1.0]],
	},
	rod = {
		cast = [
			[0.00, Vector3(0.12, -0.20, 0.32), Vector3(0.00, 0.62, 0.78), 0.14, -0.32, 1.0],
			[0.30, Vector3(0.18, 0.16, 0.12), Vector3(0.10, 0.62, -0.78), 0.14, -0.32, 1.0],
			[0.38, Vector3(0.17, 0.18, 0.18), Vector3(0.08, 0.90, -0.42), 0.14, -0.32, 1.0],
			[0.52, Vector3(0.10, -0.02, 0.44), Vector3(0.00, 0.36, 0.93), 0.14, -0.32, 1.0],
			[0.75, Vector3(0.12, -0.18, 0.34), Vector3(0.00, 0.56, 0.83), 0.14, -0.32, 1.0]],
		angle = [[0.0, Vector3(0.12, -0.20, 0.32), Vector3(0.00, 0.58, 0.81), 0.14, -0.32, 1.0]],
		reel = [
			[0.00, Vector3(0.12, -0.18, 0.34), Vector3(0.00, 0.66, 0.75), 0.14, -0.32, 1.0],
			[0.70, Vector3(0.13, -0.08, 0.24), Vector3(0.02, 0.92, 0.39), 0.14, -0.32, 1.0],
			[1.40, Vector3(0.12, -0.18, 0.34), Vector3(0.00, 0.66, 0.75), 0.14, -0.32, 1.0]],
	},
}
## Paths that go round.
const ROUND: Array[String] = ["reel"]
## What the body does with the tool where the arms had it, and for which it lets the tool hang.
const FREE: Array[String] = ["gather", "pluck", "eat", "build", "lie", "get_up", "lie_still", "sit_up", "stand_up", "fall", "rise", "land_hard"]
## Seconds from one path to another.
const PASS := 0.20

## Of now: place, way, where on the handle, and the left hand.
var at := Vector3.ZERO
var along := Vector3.UP
var held := 0.0
var apart := 0.0
var left := 0.0
## How much the arms follow the tool.
var share := 0.0

var _path: Array = []
var _time := 0.0
var _passed := 1.0
var _before: Array = []


## Goes on with what is done with a tool; `anew` when it has just begun.
func advance(delta: float, tool: String, deed: String, anew: bool) -> void:
	share = move_toward(share, float(tool != "" and deed not in FREE), delta / PASS)
	if tool == "":
		return
	var path: Array = PATHS[tool].get(deed, CARRIED[tool])
	if anew or not is_same(path, _path):
		_before = [at, along, held, apart, left] if not _path.is_empty() else []
		_passed = 0.0 if not _path.is_empty() else 1.0
		if not (anew and is_same(path, _path) and path.size() == 1):
			_time = 0.0
		_path = path
	_time += delta
	_passed = minf(_passed + delta / PASS, 1.0)
	var now := _moment(path, fmod(_time, path[-1][0]) if deed in ROUND else _time)
	if _passed < 1.0:
		now = _between(_before, now, smoothstep(0.0, 1.0, _passed))
	at = now[0]
	along = now[1]
	held = now[2]
	apart = now[3]
	left = now[4]


## Forgets the tool of before: another one is in the hand.
func change() -> void:
	_path = []


static func _moment(path: Array, time: float) -> Array:
	var k := 0
	while k < path.size() - 1 and path[k + 1][0] <= time:
		k += 1
	if k == path.size() - 1:
		return path[k].slice(1)
	var way: float = (time - path[k][0]) / (path[k + 1][0] - path[k][0])
	var a: Array = path[k].slice(1)
	var b: Array = path[k + 1].slice(1)
	var out := _between(a, b, way)
	# Through its moments the hand goes on without a halt.
	var before: Vector3 = path[maxi(k - 1, 0)][1]
	var after: Vector3 = path[mini(k + 2, path.size() - 1)][1]
	out[0] = (a[0] as Vector3).cubic_interpolate(b[0], before, after, way)
	return out


static func _between(a: Array, b: Array, way: float) -> Array:
	var turn := Quaternion((a[1] as Vector3).normalized(), (b[1] as Vector3).normalized())
	return [(a[0] as Vector3).lerp(b[0], way), Quaternion().slerp(turn, way) * (a[1] as Vector3).normalized(), lerpf(a[2], b[2], way), lerpf(a[3], b[3], way), lerpf(a[4], b[4], way)]
