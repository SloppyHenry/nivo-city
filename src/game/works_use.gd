class_name WorksUse
extends Node
## Connects the machinery of the works ([WorksState]) with the server ([WorksDesk]) and turns the
## use key at a desk or lever into its machine ([WorksMachines]).

## A desk is worked on foot or from the chair in front of it, from this close (m).
const REACH := 1.5
const MAX_DY := 1.6
const LOOK_EVERY := 0.1
const NOTICE_S := 4.0
## No answer yet: the key does nothing (s).
const WAIT_S := 0.6

var client: GameClient
var modes: PlayerModeSwitch
var machines: WorksMachines
var night: NightUse
## Metres to somebody to talk to ([StaffTalk]), INF without one: whoever is nearer has the key.
var person_far: Callable = func() -> float: return INF
var _note := HudToast.new("WerkHinweis")
var _eye := EyepieceView.new()
var _at: WorksMachines.Machine = null
var _pressed: WorksMachines.Machine = null
var _far := INF
var _look := 0.0
var _wait := 0.0


static func attach(game: Node, p_client: GameClient) -> void:
	var out := WorksUse.new()
	out.name = "WorksUse"
	out.client = p_client
	out.modes = game.get_node_or_null("PlayerModeSwitch") as PlayerModeSwitch
	var life := game.get_node_or_null("PixelViewport/SubViewport/Scene3D/CityLife")
	if life != null:
		out.machines = life.get_node_or_null(WorksMachines.NAME) as WorksMachines
		WorksLadder.attach(game, out.machines)
	out.share_key(game.get_node_or_null("NachtNutzen") as NightUse)
	game.add_child(out)
	var hud := game.get_node_or_null("Hud")
	if hud != null:
		hud.add_child(out._eye)
		hud.add_child(out._note)
		hud.add_child(ActionPrompt.use_key("WerkPrompt", out.verb))


## Seats and shop counters nearer than the desk keep the use key, and the other way round.
func share_key(p_night: NightUse) -> void:
	night = p_night
	if night == null:
		return
	var counter := night.counter_far
	night.counter_far = func() -> float: return minf(float(counter.call()), distance())


func _ready() -> void:
	WorksState.forget()
	WorksState.wish = _send
	WorksState.wish_work = _work
	client.taxi_answered.connect(_on_answer)
	client.rejected.connect(_on_rejected)
	WindTurbine.weather = _weather
	client.welcomed.connect(func(_s: ClientState) -> void: client.request(WorksMessage.ask))


## Wind (0 to 1), game second and snow cover for the wind turbines.
func _weather() -> Array:
	var seconds := client.server_time.seconds
	var now := WeatherSettings.sample(seconds, client.state.weather)
	return [float(now["wind"]), seconds, float(now["schneedecke"])]


func _exit_tree() -> void:
	WindTurbine.weather = Callable()
	WorksState.forget()


## Metres to the desk in reach, INF without one.
func distance() -> float:
	return _far


## What the use key does here, "" for nothing.
func verb() -> String:
	if _at == null or _wait > 0.0 or _eye.visible or night != null and night.wants_key():
		return ""
	if float(person_far.call()) < _far:
		return ""
	return _at.verb()


func _physics_process(delta: float) -> void:
	_wait = maxf(_wait - delta, 0.0)
	_look -= delta
	if _look > 0.0:
		return
	_look = LOOK_EVERY
	_at = null
	_far = INF
	if machines == null or modes == null or modes.mode != PlayerModeSwitch.Mode.FUSS:
		return
	if modes.avatar == null or MouseCapture.blocked(get_tree()):
		return
	var here := modes.avatar.global_position
	_at = machines.at_desk(here, REACH, MAX_DY)
	if _at != null:
		_far = WorksReach.distance(_at, machines.get_viewport().get_camera_3d(), here)


func _unhandled_input(event: InputEvent) -> void:
	if verb().is_empty() or not event.is_action_pressed("interact"):
		return
	get_viewport().set_input_as_handled()
	press()


## Works the machine in reach.
func press() -> void:
	_wait = WAIT_S
	if _at.plan.has(EyepieceView.FIELD):
		var why := _eye.open(_at, modes.avatar)
		if not why.is_empty():
			_say(why)
		return
	_pressed = _at
	WorksState.work(_at.site, _at.key, _at.label())


func _send(site: String, stop: int) -> void:
	client.request(
		func(id: int, player: String) -> Dictionary:
			return WorksMessage.call_lift(id, player, site, stop)
	)


func _work(site: String, device: String) -> void:
	client.request(
		func(id: int, player: String) -> Dictionary:
			return WorksMessage.work(id, player, site, device)
	)


func _on_answer(msg: Dictionary) -> void:
	if str(msg["typ"]) != WorksMessage.WERK_STAND:
		return
	WorksState.take(msg["anlagen"] as Array)
	if _pressed == null or not msg.has("anfrage_id"):
		return
	var news: Array = _pressed.plan.get("meldung", [])
	var to := int(_pressed.stand()[1])
	if to < news.size() and not str(news[to]).is_empty():
		_say(str(news[to]))
	_pressed = null


func _on_rejected(code: String, text: String) -> void:
	if code == WorksDesk.ERR_WORKS and _pressed != null:
		_pressed = null
		_say(text, NeonPalette.UI_FOCUS)


func _say(text: String, color: Color = NeonPalette.UI_TEXT) -> void:
	if _note.is_inside_tree():
		_note.say(text, NOTICE_S, color)
