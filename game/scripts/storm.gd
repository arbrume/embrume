## Storms: their signs, what they do to the castaway in the open, to buildings, fires and the sea.
## The weather itself comes from `Sky3D`; the rules for what gives way are in `Wear`.
class_name Storm
extends Node

signal said(text: String)

## Wind at which a storm begins to be felt as one, and at which it is one in full, in m/s.
const RISING := 14.0
const FULL := 21.0
## Hours that the signs come before a storm.
const AHEAD := 3.0
## Hours between two looks at what the wind has done, at the pace of the clock.
const STEP := 0.05

var landscape: Landscape
var sky: Sky3D
var crafting: Crafting
var player: Player
## How much of a storm there is where the castaway is, from 0 to 1, before any shelter.
var force := 0.0
## Share of the wind that land and trees keep off the castaway.
var lee := 0.0
## Hours until a storm that is on its way, INF for none, and the wind it brings.
var coming := INF
var brings := Vector2.ZERO

var _hours := INF
var _wait := 0.0
var _told := ""
var _calm := 0.0
var _gust := 8.0
var _shelters := {}


func setup(land: Landscape, air: Sky3D, craft: Crafting, who: Player) -> void:
	landscape = land
	sky = air
	crafting = craft
	player = who


static func strength(wind: float) -> float:
	return smoothstep(RISING, FULL, wind)


## What the wind did before now is done with, as when a game is loaded.
func forget() -> void:
	_hours = INF
	_told = ""
	_shelters.clear()


## Share of a wind towards `way` that the land and the trees upwind of a place keep off.
func lee_at(at: Vector3, way: Vector2) -> float:
	if way.length() < 0.01:
		return 0.0
	var from := -way.normalized()
	var slope := 0.0
	for reach: float in [12.0, 25.0, 50.0, 90.0, 150.0]:
		var up := landscape.world.height(at.x + from.x * reach, at.z + from.y * reach) - at.y - 1.5
		slope = maxf(slope, up / reach)
	var crowns := 0.0
	for reach: float in [4.0, 12.0, 24.0]:
		var up := Vector2(at.x, at.z) + from * reach
		if landscape.world.height(up.x, up.y) > 0.5:
			crowns += (1.0 - landscape.world.ground(up.x, up.y).z) / 3.0
	return Wear.lee(slope, crowns)


## The wind at a place that stays where it is, less what land and trees keep off.
func _wind_on(name: String, at: Vector3, hours: float) -> float:
	var wind: Vector2 = sky.weather_at(at.x, at.z, hours).wind
	if wind.length() < Wear.LEAST:
		return wind.length()
	var key := "%s %d" % [name, roundi(wind.angle() / TAU * 16.0)]
	if not _shelters.has(key):
		_shelters[key] = lee_at(at, wind)
	return wind.length() * (1.0 - _shelters[key])


## The wind that raises the sea: before a storm its swell runs ahead of it.
func sea_wind() -> Vector2:
	if coming >= AHEAD:
		return sky.wind
	var ahead := brings * lerpf(0.95, 0.60, coming / AHEAD)
	return ahead if ahead.length() > sky.wind.length() else sky.wind


## Share of the pace that is left to one who walks towards `way`.
func against(way: Vector3) -> float:
	if force <= 0.0 or way.length() < 0.1 or crafting.cover(player.position).walls > 0.6:
		return 0.0
	return force * (1.0 - lee) * maxf(-sky.wind.normalized().dot(Vector2(way.x, way.z).normalized()), 0.0)


func advance(delta: float) -> void:
	_wait -= delta
	force = strength(sky.wind.length())
	if _wait < 0.0:
		_wait = 1.0
		lee = lee_at(player.position, sky.wind)
		_look_ahead()
		_tell()
	landscape.sounds.hushed = coming < AHEAD or force > 0.0
	_push(delta)
	var past := clampf(sky.hours - _hours, 0.0, 48.0) if _hours < INF else 0.0
	if _hours == INF or sky.hours < _hours:
		_hours = sky.hours
	elif past >= STEP:
		var steps := clampi(int(past / STEP), 1, 60)
		for k in steps:
			_work(_hours + past * (k + 1) / steps, past / steps)
		_hours = sky.hours


func _look_ahead() -> void:
	coming = INF
	if force > 0.3:
		return
	for k in range(1, 9):
		var wind: Vector2 = sky.weather_at(player.position.x, player.position.z, sky.hours + k * 0.5).wind
		if strength(wind.length()) > 0.3:
			if coming == INF:
				coming = k * 0.5
				brings = wind
			elif wind.length() > brings.length():
				brings = wind


func _tell() -> void:
	if force > 0.55:
		_calm = 0.0
		if _told != "here":
			_told = "here"
			said.emit("The storm is here. Get out of the wind and the rain, and off the water.")
	elif coming < AHEAD:
		if _told == "":
			_told = "signs"
			said.emit("The birds have fallen silent and a swell runs in: a storm is coming.")
	elif _told != "" and force < 0.05:
		_calm += 1.0
		if _calm > 20.0:
			if _told == "here":
				said.emit("The storm has passed. See what it did to your roof, your fires and your boats.")
			_told = ""
			_calm = 0.0


## Gusts throw one about who stands in the open.
func _push(delta: float) -> void:
	var wind := sky.wind.length() * (1.0 - lee)
	if wind < 19.0 or player.boat or player.swimming or player.lying != null or crafting.cover(player.position).walls > 0.4:
		_gust = maxf(_gust, 4.0)
		return
	_gust -= delta * wind / 20.0
	if _gust < 0.0:
		_gust = randf_range(7.0, 15.0)
		player.velocity += Vector3(sky.wind.x, 0, sky.wind.y) * 0.18
		player.fighting.shake(0.5 if wind < 25.0 else 1.5, wind >= 25.0)
		if wind >= 25.0:
			player.ail(3.0, "the storm")


## What the wind does in some hours to all that stands.
func _work(hours: float, past: float) -> void:
	var building := crafting.building
	for h in range(building.houses.size() - 1, -1, -1):
		var house := building.houses[h]
		var at: Vector3 = house.frame.origin
		var wind := _wind_on(str(at.snapped(Vector3.ONE)), at + Vector3(0, 1.5, 0), hours)
		if wind < Wear.LEAST:
			continue
		for name: String in house.pieces.keys():
			if not house.pieces.has(name):
				continue
			var piece: Dictionary = house.pieces[name]
			var facts := building.bearing(piece)
			var more := Wear.gain(Wear.load_of(wind, piece.kind, facts.low, facts.open), facts.hold, piece.wear, past)
			if more <= 0.0:
				continue
			var stage := int(piece.wear * 5.0)
			building.set_wear(piece, piece.wear + more)
			if piece.wear >= 1.0:
				_down(building.remove(piece, true).size(), piece.at.origin)
			elif int(piece.wear * 5.0) > stage:
				_creak(piece.at.origin)
	for p in crafting.places.duplicate():
		_wear_place(p, hours, past)


func _wear_place(p: Dictionary, hours: float, past: float) -> void:
	var at: Vector3 = p.node.global_position
	if not p.has("fuel") and p.kind != "shelter":
		return
	var wind := _wind_on(str(at.snapped(Vector3.ONE)), at + Vector3(0, 1.0, 0), hours)
	if p.kind == "shelter":
		var more := Wear.gain(Wear.load_of(wind, p.kind, false, false), Wear.LEAN_TO, p.get("wear", 0.0), past)
		if more > 0.0:
			crafting.set_wear(p, p.get("wear", 0.0) + more)
			if p.wear >= 1.0:
				_creak(at)
				said.emit("The storm has torn down your lean-to.")
				crafting.lose(p)
	elif p.fuel > 0.0 and quenches(p, wind, sky.weather_at(at.x, at.z, hours).rain):
		p.wet = p.fuel
		p.fuel = 0.0
		if at.distance_to(player.position) < 40.0:
			said.emit("The storm has put out the %s." % Furniture.ALL[p.kind].name.to_lower())


## Whether wind and rain put out a fire: not one under a roof.
func quenches(p: Dictionary, wind: float, rain: float) -> bool:
	return (wind > 17.0 or wind > 12.0 and rain > 2.0) and not crafting.roofed(p)


## Whether a fire would go out at once if it were lit now.
func too_wild(p: Dictionary) -> bool:
	var at: Vector3 = p.node.global_position
	return quenches(p, sky.wind.length() * (1.0 - lee_at(at + Vector3(0, 1.0, 0), sky.wind)), sky.here.rain)


func _creak(at: Vector3) -> void:
	var away := at.distance_to(player.position)
	if away < 60.0:
		landscape.sounds.crack(-6.0 - away * 0.35)


func _down(count: int, at: Vector3) -> void:
	_creak(at)
	if at.distance_to(player.position) < 200.0:
		said.emit("The storm takes down %s." % ("a piece of the building" if count == 1 else "%d pieces of the building" % count))
