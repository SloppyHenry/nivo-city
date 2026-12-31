class_name RidesUse
extends Node
## Connects the rides ([Rides]) with the server ([RidesDesk]) and turns the use key at the desk of
## the operator into the switch one looks at.

## A switch is worked from this close to it on the ground (m).
const REACH := 1.9
const MAX_DY := 1.6
const LOOK_EVERY := 0.1
const NOTICE_S := 4.0
const WAIT_S := 0.4

var client: GameClient
var modes: PlayerModeSwitch
var night: NightUse
var _note := HudToast.new("FahrtHinweis")
var _wheel: BigWheel = null
var _switch := ""
var _look := 0.0
var _wait := 0.0


static func attach(game: Node, p_client: GameClient) -> void:
	var out := RidesUse.new()
	out.name = "RidesUse"
	out.client = p_client
	out.modes = game.get_node_or_null("PlayerModeSwitch") as PlayerModeSwitch
	out.night = game.get_node_or_null("NachtNutzen") as NightUse
	game.add_child(out)
	var hud := game.get_node_or_null("Hud")
	if hud != null:
		hud.add_child(out._note)
		hud.add_child(ActionPrompt.use_key("FahrtPrompt", out.verb))


func _ready() -> void:
	RideState.forget()
	RideState.wish = _send
	client.taxi_answered.connect(_on_answer)
	client.rejected.connect(_on_rejected)
	client.welcomed.connect(func(_s: ClientState) -> void: client.request(RideMessage.ask))


func _exit_tree() -> void:
	RideState.forget()


## What the use key does here, "" for nothing.
func verb() -> String:
	if _wheel == null or not is_instance_valid(_wheel) or _wait > 0.0:
		return ""
	return "" if night != null and night.wants_key() else _wheel.desk.verb(_switch)


func _physics_process(delta: float) -> void:
	_wait = maxf(_wait - delta, 0.0)
	_look -= delta
	if _look > 0.0:
		return
	_look = LOOK_EVERY
	_wheel = null
	if modes == null or modes.mode != PlayerModeSwitch.Mode.FUSS or modes.avatar == null:
		return
	if MouseCapture.blocked(get_tree()):
		return
	var here := modes.avatar.global_position
	var facing := Vector3(sin(modes.avatar.yaw), 0.0, cos(modes.avatar.yaw))
	for w: BigWheel in Rides.all():
		_switch = w.desk.looked_at(here, facing, REACH, MAX_DY)
		if not _switch.is_empty():
			_wheel = w
			return


func _unhandled_input(event: InputEvent) -> void:
	if verb().is_empty() or not event.is_action_pressed("interact"):
		return
	get_viewport().set_input_as_handled()
	press()


func press() -> void:
	_wait = WAIT_S
	RideState.work(_wheel.site, _switch, modes.avatar.global_position)


func _send(site: String, key: String) -> void:
	client.request(
		func(id: int, player: String) -> Dictionary: return RideMessage.work(id, player, site, key)
	)


func _on_answer(msg: Dictionary) -> void:
	if str(msg["typ"]) == RideMessage.FAHRT_STAND:
		RideState.take(msg["anlagen"] as Array)


func _on_rejected(code: String, text: String) -> void:
	if code == RidesDesk.ERR_RIDE:
		_note.say(text, NOTICE_S, NeonPalette.UI_FOCUS)
