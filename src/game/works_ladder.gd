class_name WorksLadder
extends Node
## Ladders of the works (list `leitern`): the use key takes hold, forward climbs, back goes down,
## and the use key lets go at a landing. Meanwhile the figure hangs at the ladder, whatever is
## around it; a ladder in a nacelle turns with it ([WindTurbine]).

const REACH := 0.85
const LEVEL := 0.7
## Climbing, and quickly with the running key (m/s).
const SPEED := Vector2(1.1, 2.4)
## The figure lets go this close to a landing (m).
const LANDING := 0.8
const LOOK_EVERY := 0.1

var modes: PlayerModeSwitch
var machines: WorksMachines
## Ladder in reach or climbed: {plan, place, site}; empty for none.
var _at := {}
var _climbing := false
var _y := 0.0
var _look := 0.0
var _before := Callable()


static func attach(game: Node, p_machines: WorksMachines) -> void:
	var out := WorksLadder.new()
	out.name = "WorksLadder"
	out.modes = game.get_node_or_null("PlayerModeSwitch") as PlayerModeSwitch
	out.machines = p_machines
	game.add_child(out)
	var hud := game.get_node_or_null("Hud")
	if hud != null:
		hud.add_child(ActionPrompt.use_key("LeiterPrompt", out.verb))


func verb() -> String:
	if _at.is_empty():
		return ""
	if not _climbing:
		return "Leiter hochsteigen" if _stop_near(_y) == 0 else "Auf die Leiter steigen"
	return "" if _stop_near(_y) < 0 else "Leiter loslassen"


func _physics_process(delta: float) -> void:
	var avatar := modes.avatar if modes != null else null
	if avatar == null or modes.mode != PlayerModeSwitch.Mode.FUSS:
		_climbing = false
		_at = {}
		return
	if _climbing:
		_climb(delta)
		return
	_look -= delta
	if _look <= 0.0:
		_look = LOOK_EVERY
		_at = _find(avatar.global_position)


func _unhandled_input(event: InputEvent) -> void:
	if verb().is_empty() or not event.is_action_pressed("interact"):
		return
	get_viewport().set_input_as_handled()
	if _climbing:
		let_go()
	else:
		take_hold()


func take_hold() -> void:
	var avatar := modes.avatar
	_climbing = true
	_before = avatar.blocker
	avatar.blocker = _hang


## Lets go at the nearest landing.
func let_go() -> void:
	var stop := _stop_near(_y)
	if stop < 0:
		return
	var avatar := modes.avatar
	avatar.blocker = _before
	_climbing = false
	avatar.global_position = _place(_at, stop) * beside(_at["plan"], stop)
	_at = {}


## Where one stands next to landing [param stop] of the ladder [param plan].
static func beside(plan: Dictionary, stop: int) -> Vector3:
	var stops: Array = plan["halte"]
	var last := stop == stops.size() - 1 and plan.has("oben")
	var at: Array = plan["oben"] if last else plan["neben"]
	return Vector3(at[0], float(stops[stop]) + 0.02, at[1])


func _climb(delta: float) -> void:
	var stops: Array = _at["plan"]["halte"]
	if not MouseCapture.blocked(get_tree()):
		var way := Input.get_axis("move_back", "move_forward")
		var speed := SPEED.y if Input.is_action_pressed("avatar_run") else SPEED.x
		_y = clampf(_y + way * speed * delta, stops[0], stops[-1])


## Stands in for the walls of [AvatarController] while the figure climbs.
func _hang(_from: Vector3, _to: Vector3) -> Variant:
	var place := _place(_at)
	var at: Array = _at["plan"]["at"]
	var turn := place.basis.get_euler().y
	modes.avatar.yaw = turn + deg_to_rad(float(_at["plan"]["blick"]))
	return place * Vector3(at[0], _y, at[1])


## Axes of the ladder [param l], or of its landing [param stop]: a ladder in the nacelle turns with
## it, and so does the way out at the top of one that leads up into it (`oben_an_gondel`).
func _place(l: Dictionary, stop := -1) -> Transform3D:
	var plan: Dictionary = l["plan"]
	var out: Transform3D = l["place"]
	var turns := bool(plan.get("an_gondel", false))
	if stop == (plan["halte"] as Array).size() - 1:
		turns = turns or bool(plan.get("oben_an_gondel", false))
	if not turns:
		return out
	return out * Transform3D(Basis(Vector3.UP, WindTurbine.yaw_of(get_tree(), l["site"])))


## Landing of the ladder at hand next to the height [param y], -1 for none.
func _stop_near(y: float) -> int:
	var stops: Array = _at["plan"]["halte"]
	for i: int in stops.size():
		if absf(float(stops[i]) - y) < LANDING:
			return i
	return -1


func _find(here: Vector3) -> Dictionary:
	if machines == null:
		return {}
	var best := REACH
	var out := {}
	for l: Dictionary in machines.ladders:
		var spot: Transform3D = l["place"]
		if (spot.origin - here).slide(Vector3.UP).length() > WorksMachines.LADDER_NEAR_M:
			continue
		var stops: Array = l["plan"]["halte"]
		for i: int in stops.size():
			var p := _place(l, i).affine_inverse() * here
			var way := beside(l["plan"], i) - p
			var far := Vector2(way.x, way.z).length()
			var at: Array = l["plan"]["at"]
			far = minf(far, Vector2(p.x - float(at[0]), p.z - float(at[1])).length())
			if absf(way.y) < LEVEL and far < best:
				best = far
				out = l
				_y = float(stops[i])
	return out
