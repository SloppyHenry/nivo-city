class_name ChargeUse
extends Node
## Charging stations for the player on foot: the use key plugs in the own car parked beside one
## and ends the charge again. The server decides ([MobilDesk]); [MobilView] shows the state.

const REACH := 1.6
const LOOK_EVERY := 0.1
const NOTICE_S := 4.0
## No answer yet: the key does nothing (s).
const WAIT_S := 1.0
const FULL := 100

var client: GameClient
var modes: PlayerModeSwitch
var view: MobilView
## The car must stand this close to the station (m); the server's own rule.
var car_reach := float(LifeRules.car_rates().get("lade_abstand_m", 0.0))
var _note := HudToast.new("LadeHinweis")
var _at := ""
var _verb := ""
var _look := 0.0
var _wait := 0.0
var _asked := false
## Did a charge run when the key was pressed?
var _ran := false
## Other things on foot that cars have to be nearer than ([member PlayerModeSwitch.boat_near]).
var _others := Callable()


static func attach(game: Node, p_client: GameClient) -> void:
	var found := game.get_node_or_null("PixelViewport/SubViewport/Scene3D/MobilView") as MobilView
	if found == null or found.stations.is_empty():
		return
	var out := ChargeUse.new()
	out.name = "ChargeUse"
	out.client = p_client
	out.modes = game.get_node("PlayerModeSwitch") as PlayerModeSwitch
	out.view = found
	# The use key also gets into cars, and the own one stands right here: at the station it waits.
	out._others = out.modes.boat_near
	out.modes.boat_near = out.distance
	p_client.rejected.connect(out._on_rejected)
	p_client.state_changed.connect(out._on_state)
	game.add_child(out)
	game.get_node("Hud").add_child(out._note)
	game.get_node("Hud").add_child(ActionPrompt.use_key("LadePrompt", out.verb))


func verb() -> String:
	return _verb if _wait <= 0.0 else ""


func distance() -> float:
	if not _verb.is_empty():
		return 0.0
	return float(_others.call()) if _others.is_valid() else INF


## What the use key does at [param station] for [param life], "" for nothing.
static func verb_at(station: Dictionary, life: Dictionary, reach: float) -> String:
	var running: Variant = life.get("ladung")
	if running is Dictionary:
		return "Laden beenden" if str(running.get("saeule", "")) == str(station["id"]) else ""
	var spot := OwnCarRules.parked_spot(life)
	if spot.is_empty():
		return ""
	var way := Vector2(float(spot["x"]) - station["x"], float(spot["z"]) - station["z"])
	return "Auto laden" if way.length() <= reach else ""


func _physics_process(delta: float) -> void:
	_wait = maxf(_wait - delta, 0.0)
	_look -= delta
	if _look > 0.0:
		return
	_look = LOOK_EVERY
	_at = ""
	_verb = ""
	if modes.mode != PlayerModeSwitch.Mode.FUSS or modes.avatar == null or modes.indoors:
		return
	if MouseCapture.blocked(get_tree()):
		return
	var station := view.station_near(modes.avatar.global_position, REACH)
	if not station.is_empty() and not view.is_taken(str(station["id"])):
		_at = str(station["id"])
		_verb = verb_at(station, client.state.life, car_reach)


func _unhandled_input(event: InputEvent) -> void:
	if _verb.is_empty() or not event.is_action_pressed("interact"):
		return
	get_viewport().set_input_as_handled()
	if _wait <= 0.0:
		press()


func press() -> void:
	_wait = WAIT_S
	_asked = true
	var station := _at
	var ends := client.state.life.get("ladung") is Dictionary
	_ran = target(client.state.life) > 0
	client.request(
		func(id: int, player: String) -> Dictionary:
			if ends:
				return MobilMessage.simple(MobilMessage.LADEN_BEENDEN, id, player)
			return MobilMessage.start_charge(id, player, station)
	)


func _on_state(state: ClientState) -> void:
	var until := target(state.life)
	if not _asked or (until > 0) == _ran:  # some other news
		return
	_asked = false
	_note.say("Dein Auto lädt bis %d %%" % until if until > 0 else "Laden beendet", NOTICE_S)


func _on_rejected(code: String, text: String) -> void:
	if _asked and code == LifeDesk.ERR_LIFE:
		_asked = false
		_note.say(text, NOTICE_S, NeonPalette.UI_FOCUS)


## Battery level (%) at which the running charge of [param life] stops; 0 without one.
static func target(life: Dictionary) -> int:
	var running: Variant = life.get("ladung")
	if not running is Dictionary:
		return 0
	for car: Variant in life.get("fahrzeuge", []):
		if car is Dictionary and int(car.get("akku_max", 0)) > 0:
			return int(running["wh_ziel"]) * FULL / int(car["akku_max"])
	return 0
