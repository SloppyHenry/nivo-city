class_name ParkingUse
extends Node
## Car parks for the player (docs/concepts/PARKING.md): passes the state of the server on to the
## [ParkingWorld] and turns the use key at a machine into its button: ticket at the entrance,
## paying on foot, the way out. The server decides; what it says is shown as a notice.

## A machine is used on foot from this close (m).
const REACH := 2.2
const MAX_DY := 1.5
const LOOK_EVERY := 0.2
## The amount grows with time: asked anew this often while standing at a machine (s).
const ASK_EVERY := 5.0
const NOTICE_S := 4.0
## No answer yet: the key does nothing (s).
const WAIT_S := 1.0

var client: GameClient
var modes: PlayerModeSwitch
var drive: DriveController
var world: ParkingWorld
## Own ticket {anlage, seit, betrag, frei_bis, offen}; only `offen` without one.
var ticket: Dictionary = {}
var _note := HudToast.new("ParkHinweis")
var _type := ""
var _site := ""
var _look := 0.0
var _ask := 0.0
var _wait := 0.0


static func attach(game: Node, p_client: GameClient) -> void:
	var life := game.get_node_or_null("PixelViewport/SubViewport/Scene3D/CityLife") as CityLife
	var found := life.get_node_or_null(ParkingWorld.NAME) as ParkingWorld if life else null
	if found == null:
		return
	var out := ParkingUse.new()
	out.name = "ParkingUse"
	game.add_child(out)
	out.setup(p_client, found, game.get_node("PlayerModeSwitch") as PlayerModeSwitch)
	out.drive = game.get_node("DriveController") as DriveController
	game.get_node("Hud").add_child(out._note)
	game.get_node("Hud").add_child(ActionPrompt.use_key("ParkPrompt", out.verb))


func setup(p_client: GameClient, p_world: ParkingWorld, p_modes: PlayerModeSwitch) -> void:
	client = p_client
	world = p_world
	modes = p_modes
	client.taxi_answered.connect(_on_answer)
	client.rejected.connect(_on_rejected)
	client.welcomed.connect(func(_s: ClientState) -> void: ask())


## What the use key does here, "" for nothing.
func verb() -> String:
	if _wait > 0.0:
		return ""
	match _type:
		ParkingMessage.PARKEN_EINFAHRT:
			return "Parkschein ziehen"
		ParkingMessage.PARKEN_ZAHLEN:
			return "Parkschein bezahlen (%d CR)" % due()
		ParkingMessage.PARKEN_AUSFAHRT:
			var here := str(ticket.get("anlage", "")) == _site and due() > 0
			return "Bezahlen und ausfahren (%d CR)" % due() if here else "Schranke öffnen"
	return ""


## What the ticket costs right now, with the rest from before.
func due() -> int:
	return int(ticket.get("betrag", 0)) + int(ticket.get("offen", 0))


func _physics_process(delta: float) -> void:
	_wait = maxf(_wait - delta, 0.0)
	_look -= delta
	_ask -= delta
	if _look > 0.0:
		return
	_look = LOOK_EVERY
	var was := _site
	_find()
	if not _site.is_empty() and (_site != was or _ask <= 0.0):
		ask()


## Which button is in reach.
func _find() -> void:
	_type = ""
	_site = ""
	if world.views.is_empty() or MouseCapture.blocked(get_tree()):
		return
	if modes.mode == PlayerModeSwitch.Mode.AUTO and drive != null and drive.car != null:
		var hit := world.machine(drive.car.position)
		if hit.size() == 2:
			_site = hit[0]
			var way_in := hit[1] == "ein"
			if way_in and _has_ticket(_site):
				return
			_type = ParkingMessage.PARKEN_EINFAHRT if way_in else ParkingMessage.PARKEN_AUSFAHRT
	elif modes.mode == PlayerModeSwitch.Mode.FUSS and modes.avatar != null:
		_site = machine_at(world, modes.avatar.position)
		if _has_ticket(_site) and due() > 0:
			_type = ParkingMessage.PARKEN_ZAHLEN


func _has_ticket(site: String) -> bool:
	return not site.is_empty() and str(ticket.get("anlage", "")) == site


## Site whose machine somebody at [param at] can reach; "" without one.
static func machine_at(p_world: ParkingWorld, at: Vector3) -> String:
	for view: ParkingSiteView in p_world.views:
		for spot: Vector3 in view.machines:
			var way := spot - at
			if absf(way.y) < MAX_DY and Vector2(way.x, way.z).length() < REACH:
				return view.site
	return ""


func _unhandled_input(event: InputEvent) -> void:
	if verb().is_empty() or not event.is_action_pressed("interact"):
		return
	get_viewport().set_input_as_handled()
	press()


## Presses the button in reach.
func press() -> void:
	var type := _type
	var site := _site
	_wait = WAIT_S
	client.request(
		func(id: int, player: String) -> Dictionary:
			if type == ParkingMessage.PARKEN_EINFAHRT:
				return ParkingMessage.enter(id, player, site, _car_size())
			return ParkingMessage.button(type, id, player, site)
	)


func ask() -> void:
	_ask = ASK_EVERY
	client.request(ParkingMessage.ask)


## Length, width and height of the car at the wheel (m).
func _car_size() -> Vector3:
	if drive == null or drive.car == null:
		return ParkingSites.CAR_SIZE
	var half := drive.car.half_size()
	var high := drive.car.model.hoehe_m if drive.car.model != null else ParkingSites.CAR_SIZE.z
	return Vector3(half.y * 2.0, half.x * 2.0, high)


func _on_answer(msg: Dictionary) -> void:
	match str(msg["typ"]):
		ParkingMessage.PARKEN_STAND:
			_news(msg["schein"] as Dictionary)
			ticket = msg["schein"]
			world.show_state(msg["anlagen"] as Array)
		ParkingMessage.PARKEN_UMGESETZT:
			_say("Dein Auto stand in der Spur und steht jetzt auf Platz %s" % msg["platz"])


## Says what happened to the ticket.
func _news(now: Dictionary) -> void:
	var had := ticket.has("anlage")
	if now.has("anlage") and not had:
		_say("Parkschein gezogen, die Schranke geht auf")
	elif had and now.has("anlage") and int(ticket["betrag"]) > 0 and int(now["betrag"]) == 0:
		_say("Bezahlt. Gute Fahrt!")


func _on_rejected(code: String, text: String) -> void:
	if code == ParkingDesk.ERR_PARKING:
		_wait = 0.0
		_say(text, NeonPalette.UI_FOCUS)


func _say(text: String, color: Color = NeonPalette.UI_TEXT) -> void:
	if _note.is_inside_tree():
		_note.say(text, NOTICE_S, color)
