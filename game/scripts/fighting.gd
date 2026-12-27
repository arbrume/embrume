## The castaway in a fight: blows with axe and spear, the dodge, the block, wounds, and how all of it
## shows and sounds. What a blow does is decided in `Blows`.
class_name Fighting
extends Node

const DODGE_COST := 16.0
const DODGE_LONG := 0.42
## Seconds from the click to the moment the blow lands, and to that when a thrown spear leaves the hand.
const SWING := 0.40
const LOOSE := 0.48

var player: Player
## The guard is up.
var guard := false
## Share of health that does not come back until it heals, in points.
var wounds := 0.0
## Seconds without power over the body.
var stun := 0.0
## Turn of the view by a blow: up, and to the side.
var tilt := Vector2.ZERO
## The animal last struck: its `name`, itself as `one`, its `full` health, and when, `at`.
var foe := {}

var _dodge := 0.0
## Seconds until the next leap.
var _again := 0.0
var _way := Vector3.ZERO
var _lands := 0.0
var _looses := 0.0
## Seconds since the last blow began.
var _since := 9.0
## The leap that the body makes, and the turn of the body for it, from where the eyes look.
var _leap := ""
var _aside := 0.0
## The guard that the body holds.
var _held := ""
var _weapon := ""
var _down := false
var _pain := 0.0
var _side := Vector2.ZERO
var _veil := ColorRect.new()


func setup(who: Player) -> void:
	player = who
	var layer := CanvasLayer.new()
	layer.layer = 0
	add_child(layer)
	_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/pain.gdshader")
	_veil.material = material
	layer.add_child(_veil)


func _act(deed: String, instead := "") -> void:
	if player.boat or player.swimming:
		return
	if player.body.knows(deed):
		player.body.act(deed)
	elif player.body.knows(instead):
		player.body.act(instead)


func armed() -> bool:
	return player.held() in Blows.REACH


## Keeps in mind which animal a blow has met.
func struck(name: String, one: Dictionary, full: float) -> void:
	foe = {name = name, one = one, full = full, at = Time.get_ticks_msec()}


## Raises the guard or lets it down.
func raise(up: bool) -> void:
	up = up and not player.busy and not helpless() and player.boat == null and not player.swimming and player.held() != "rod"
	guard = up
	_hold()


## The body holds the guard with what is in the hand, or lets it down.
func _hold() -> void:
	var weapon := player.held()
	var how := "guard_" + (weapon if weapon != "" else "bare") if guard else ""
	if how != "" and (not player.body.acting() or player.body.acting(_held) and how != _held):
		_act(how)
	elif how == "" and _held != "" and player.body.acting(_held):
		player.body.leave()
	_held = how


## Leaps where the keys point, or back; nothing touches the castaway on the way.
func dodge() -> bool:
	if _again > 0.0 or helpless() or player.busy or player.boat or player.swimming or not player.on_ground():
		return false
	if player.stamina < DODGE_COST:
		player.said.emit("Too tired.")
		return false
	var input := Input.get_vector("left", "right", "forward", "back")
	_way = Basis(Vector3.UP, player.yaw) * (Vector3(input.x, 0, input.y).normalized() if input != Vector2.ZERO else Vector3.BACK)
	_dodge = DODGE_LONG
	_again = DODGE_LONG + 0.40
	guard = false
	_lands = 0.0
	_looses = 0.0
	player.stamina -= DODGE_COST
	player.landscape.sounds.step(player.landscape.footing(player.position), 6.0)
	# Aslant, the body turns and leaps ahead or back.
	_aside = 0.0
	if absf(input.y) < 0.3 and input != Vector2.ZERO:
		_leap = "dodge_left" if input.x < 0.0 else "dodge_right"
	else:
		_leap = "dodge_forward" if input.y < 0.0 else "dodge_back"
		_aside = atan2(-input.x, -input.y) if input.y < 0.0 else atan2(input.x, input.y) if input != Vector2.ZERO else 0.0
	_act(_leap)
	return true


## The heading of the body in a leap, null without one.
func heading() -> Variant:
	return player.yaw + _aside if _leap != "" else null


func dodging() -> bool:
	return _dodge > 0.0


## The castaway cannot act: staggering, or in the middle of a leap.
func helpless() -> bool:
	return stun > 0.0 or _dodge > 0.0 or _lying()


## On the ground after a fall, or on the way up.
func _lying() -> bool:
	return _down or (player.body.has_method("down") and player.body.call("down"))


## Gets up; in water or aboard, at once.
func _up() -> void:
	_down = false
	if not player.boat and not player.swimming and player.body.knows("rise"):
		player.body.act("rise")
	elif player.body.has_method("keep"):
		player.body.call("keep", "")


## Share of the usual pace.
func pace() -> float:
	return 0.5 if guard else 1.0


## The velocity of the walker, changed by a body that moves by itself. A leap goes where the keys
## pointed; its length, 2.3 m, is that of the movement.
func carried(velocity: Vector3) -> Vector3:
	var along := player.body.carried()
	if _leap != "" and not player.body.acting(_leap):
		_leap = ""
	if _leap != "":
		along = _way * along.length()
		# Back on the feet, one may go on at once.
		if _dodge <= 0.0 and along.length() < 1.0 and player.goes():
			player.body.leave()
			_leap = ""
	return velocity if along == Vector3.ZERO else Vector3(along.x, velocity.y, along.z)


## Strikes what stands before the castaway; false when nothing there can be struck.
func strike() -> bool:
	var weapon := player.held()
	if not Blows.REACH.has(weapon) or helpless():
		return helpless()
	# A step more than the reach: what comes closer is met.
	if Blows.aimed(get_tree().get_nodes_in_group(Blows.GROUP), player.head(), player.eye_forward(), Blows.REACH[weapon] + 0.5) == null:
		return false
	if player.stamina < Blows.COST[weapon]:
		player.said.emit("Too tired.")
		return true
	player.stamina -= Blows.COST[weapon]
	guard = false
	_weapon = weapon
	_lands = SWING
	_since = 0.0
	_act("thrust" if weapon == "spear" else "strike")
	return true


## Throws the spear: it leaves the hand when the arm comes forward.
func cast() -> void:
	if _looses > 0.0 or helpless():
		return
	guard = false
	_looses = LOOSE
	_since = SWING - LOOSE
	_act("throw")


## How the hand before the eyes moves in a blow: drawn back under 0, and 1 when it lands.
func reach() -> float:
	var t := _since / SWING
	return -0.45 * smoothstep(0.0, 0.55, t) + 1.45 * smoothstep(0.6, 1.0, t) - smoothstep(1.1, 2.0, t)


func _land() -> void:
	var to := Blows.aimed(get_tree().get_nodes_in_group(Blows.GROUP), player.head(), player.eye_forward(), Blows.REACH[_weapon])
	if to == null:
		return
	player.landscape.sounds.hit(-4.0)
	mark(player.get_parent(), to.middle() + (player.head() - to.middle()).normalized() * to.girth() * 0.8)
	to.struck((Blows.AXE if _weapon == "axe" else Blows.SPEAR) * (Blows.BRONZE if player.bronze(_weapon) else 1.0), player.position)


## A puff where a blow went in.
static func mark(parent: Node, at: Vector3) -> void:
	var puff := Furniture._particles(Color(0.30, 0.03, 0.02, 0.8), 0.07, 0.6, 16, false)
	puff.one_shot = true
	puff.explosiveness = 1.0
	puff.process_material.spread = 80.0
	puff.process_material.gravity = Vector3(0, -6.0, 0)
	puff.finished.connect(puff.queue_free)
	parent.add_child(puff)
	puff.global_position = at
	puff.emitting = true


## A blow on the castaway from a place, or a fall for null; gives the health it costs.
func suffer(amount: float, from: Variant) -> float:
	var to := Vector3.ZERO if from == null else (from as Vector3) - player.position
	to.y = 0.0
	var front := (Basis(Vector3.UP, player.yaw) * Vector3.FORWARD).dot(to.normalized())
	var state := {dodging = dodging() and from != null, guard = guard and from != null, armed = armed(), stamina = player.stamina}
	var out := Blows.taken(amount, front, state)
	if out.kind == "dodged":
		return 0.0
	player.stamina = maxf(player.stamina - out.stamina, 0.0)
	wounds = minf(wounds + out.wound, 80.0)
	_pain = maxf(_pain, clampf(out.harm / 30.0, 0.15, 1.0))
	var local := Basis(Vector3.UP, player.yaw).inverse() * to.normalized()
	_side = Vector2(local.x, local.z)
	tilt = Vector2(0.10 * local.z + (0.06 if from == null else 0.0), -0.12 * local.x) * clampf(out.harm / 25.0, 0.2, 1.2)
	if out.kind == "blocked":
		_act("parry")
	if out.kind == "hit":
		player.landscape.sounds.hit(linear_to_db(clampf(out.harm / 30.0, 0.25, 1.2)))
	else:
		player.landscape.sounds.chop()
	if from != null and player.boat == null and not (out.stun > 0.0 and player.body.knows("stagger")):
		player.velocity -= to.normalized() * clampf(out.harm * 0.16, 0.5, 5.0)
	if out.stun > 0.0:
		shake(out.stun, out.down)
	return out.harm


## Takes the power over the body for some seconds, on the feet or on the ground.
func shake(seconds: float, down := false) -> void:
	if player.boat:
		return
	# Who lies already is not thrown down again.
	if _lying():
		return
	stun = maxf(stun, seconds)
	guard = false
	_lands = 0.0
	_looses = 0.0
	_down = down
	_act("fall" if down else "stagger")


## Ties a bandage about the wounds, or puts salve on them: the one asked for, else bandages first.
func bandage(asked := "") -> bool:
	if helpless():
		return false
	var with := asked if asked != "" else "bandage" if player.has("bandage") else "salve"
	if not player.has(with):
		player.said.emit("No bandage: one is made of cloth.")
		return false
	if wounds < 1.0:
		player.said.emit("No wound to bind.")
		return false
	player.gain(with, -1)
	wounds = maxf(wounds - (35.0 if with == "bandage" else 80.0), 0.0)
	player.health = minf(player.health + (12.0 if with == "bandage" else 30.0), most())
	_act("pluck", "take")
	player.landscape.sounds.pick()
	return true


## The health that the wounds leave room for.
func most() -> float:
	return 100.0 - wounds


## Heals with rest and food, and lets a blow pass off. `pace` counts the time of the game.
func advance(delta: float, pace: float, fire: float) -> void:
	_dodge = maxf(_dodge - delta, 0.0)
	_again -= delta
	if stun > 0.0:
		stun -= delta
		if stun <= 0.0 and _down:
			_up()
	if _lands > 0.0:
		_lands -= delta
		if _lands <= 0.0:
			_land()
	_since += delta
	if _looses > 0.0:
		_looses -= delta
		if _looses <= 0.0:
			player.herds.throw(player.sight(), player.ahead())
	if guard and (player.busy or player.swimming or player.boat):
		guard = false
	_hold()
	tilt *= exp(-7.0 * delta)
	_pain = move_toward(_pain, 0.0, delta * 0.9)
	var still := player.velocity.length() < 0.5 or player.boat != null
	if player.food > 30.0 and player.warmth > 40.0:
		wounds = maxf(wounds - pace * 0.03 * (3.0 if still and fire > 0.2 else 1.0) * (1.6 if player.food > 65.0 else 1.0), 0.0)
	var material: ShaderMaterial = _veil.material
	var low := smoothstep(35.0, 8.0, player.health)
	material.set_shader_parameter("pain", _pain)
	material.set_shader_parameter("side", _side)
	material.set_shader_parameter("low", low * (0.75 + 0.25 * sin(player.time * 4.2)))
	material.set_shader_parameter("cold", smoothstep(30.0, 5.0, player.warmth))
	_veil.visible = _pain > 0.0 or low > 0.0 or player.warmth < 30.0


## As after a night, or a death.
func rest(share: float) -> void:
	wounds *= 1.0 - share
	stun = 0.0
	_down = false
	if player.body.has_method("keep"):
		player.body.call("keep", "")
	_dodge = 0.0
	_lands = 0.0
	_looses = 0.0
	_pain = 0.0
	guard = false
