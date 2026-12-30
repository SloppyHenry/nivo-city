class_name MetroUse
extends Node
## The use key in a train: sitting down, then tilting the window beside the seat. Walking gets
## the figure up. The server decides ([MetroDesk]); the figure sits as soon as it says so.

## Seat above the floor of the car (m).
const SEAT_Y := 0.5
## The sit clip leans far back; so much further forward (rad) the head stays clear of the wall.
const LEAN := 0.5
## Beside the middle of the car after getting up (m).
const AISLE := 0.35
## No answer yet: the key does nothing (s).
const WAIT_S := 0.6
const NOTICE_S := 3.0
## The camera looks along the car past somebody sitting (rad).
const LOOK := 1.65

var client: GameClient
var modes: PlayerModeSwitch
var metro: MetroWorld
var _note := HudToast.new("UBahnHinweis")
var _thing := PackedInt32Array()
var _wait := 0.0
var _sat := false


static func attach(game: Node, p_client: GameClient, p_metro: MetroWorld) -> void:
	if p_metro == null or not ClassDB.class_exists(MetroCabin.NATIVE):
		return
	var out := MetroUse.new()
	out.name = "UBahnNutzen"
	out.client = p_client
	out.metro = p_metro
	out.modes = game.get_node_or_null("PlayerModeSwitch") as PlayerModeSwitch
	game.add_child(out)
	var hud := game.get_node_or_null("Hud")
	if hud != null:
		hud.add_child(out._note)
		hud.add_child(ActionPrompt.use_key("UBahnPrompt", out.verb))


func _ready() -> void:
	MetroCabin.forget()
	client.taxi_answered.connect(_on_answer)
	client.rejected.connect(_on_rejected)
	client.welcomed.connect(func(_s: ClientState) -> void: client.request(MetroMessage.ask))


func _exit_tree() -> void:
	MetroCabin.forget()


func riding() -> bool:
	return modes.avatar != null and metro.walk.where == MetroWalk.Where.TRAIN


func seated() -> bool:
	return metro.walk.seat >= 0


## What the use key does here, "" for nothing.
func verb() -> String:
	if not riding() or _wait > 0.0:
		return ""
	if _thing.is_empty():
		return "Aufstehen" if seated() else ""
	if _thing[0] == MetroMessage.SEAT:
		return "Hinsetzen"
	var walk := metro.walk
	var open := MetroCabin.mask(walk.train.line.id, walk.train.index, walk.car)
	return "Fenster schließen" if open & (1 << _thing[1]) else "Fenster kippen"


func _physics_process(delta: float) -> void:
	_wait = maxf(_wait - delta, 0.0)
	_thing = PackedInt32Array()
	if _sat and not seated():
		_sat = false  # put elsewhere while sitting
		if modes.avatar != null:
			show_seated(modes.avatar.body, false)
	if not riding() or MouseCapture.blocked(get_tree()):
		return
	var walk := metro.walk
	var own := client.state.player_id
	_thing = MetroCabin.usable(walk.train, walk.car, walk.local, own, seated())
	if seated():
		var go := Input.get_vector("move_left", "move_right", "move_back", "move_forward")
		if go.length() > 0.25:
			get_up()


func _unhandled_input(event: InputEvent) -> void:
	if verb().is_empty() or not event.is_action_pressed("interact"):
		return
	get_viewport().set_input_as_handled()
	press()


func press() -> void:
	if _thing.is_empty():
		get_up()
		return
	_wait = WAIT_S
	_send(_thing[0], _thing[1])


func get_up() -> void:
	_send(MetroMessage.UP, 0)
	_stand()


func _send(kind: int, number: int) -> void:
	client.request(
		func(id: int, player: String) -> Dictionary:
			return MetroMessage.use(id, player, kind, number)
	)


func _on_answer(msg: Dictionary) -> void:
	if str(msg["typ"]) != MetroMessage.UBAHN_STAND:
		return
	MetroCabin.take(msg)
	if not riding():
		return
	_wait = 0.0
	var walk := metro.walk
	var own := MetroCabin.seat_of(walk.train.line.id, walk.train.index, client.state.player_id)
	if own.is_empty():
		_stand()
	elif not seated() and int(own[0]) == walk.car:
		_sit(int(own[1]))


func _on_rejected(code: String, text: String) -> void:
	if code == MetroDesk.ERR_METRO and _note.is_inside_tree():
		_note.say(text, NOTICE_S, NeonPalette.UI_FOCUS)


func _sit(seat: int) -> void:
	var walk := metro.walk
	var spot: Variant = MetroCabin.seat_spot(walk.car, walk.train.cars.size(), seat)
	if spot == null:
		return
	var figure := modes.avatar
	walk.sit(seat, spot)
	figure.position = walk.train.cars[walk.car] * walk.local
	figure.yaw = MetroWalk.yaw_of(walk.train.cars[walk.car]) + facing(spot)
	figure.camera.yaw = wrapf(figure.yaw + LOOK, -PI, PI)
	show_seated(figure.body, true)
	_sat = true


func _stand() -> void:
	if not seated():
		return
	metro.walk.get_up(AISLE)
	if modes.avatar != null:
		show_seated(modes.avatar.body, false)


## Turn of somebody on the seat at [param spot], who looks across the car.
static func facing(spot: Vector2) -> float:
	return -signf(spot.x) * PI * 0.5


## Puts [param body] on a seat of the train or back on its feet.
static func show_seated(body: Avatar, on: bool) -> void:
	if body == null or body.motion == null or body.motion.is_sitting() == on:
		return
	body.position = SitFit.offset(body, SEAT_Y) if on else Vector3.ZERO
	body.motion.set_sitting(on)
	if on:
		body.motion.lean(LEAN)
