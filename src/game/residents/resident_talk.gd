class_name ResidentTalk
extends Node
## Talking to a person of the street: G near a figure asks the server (`bewohner_ansprechen`);
## the answer says name, what they are up to and how they stand with the player, and the
## resident becomes a contact. The decisions are the server's ([ResidentDesk]); this only
## looks for the nearest figure and shows the answer.

const HINT := "G: ansprechen"
const HINT_RECT := Rect2(170, 258, 300, 12)
const SHOW_SECONDS := 6.0
## The nearest figure within this distance (m) is addressed.
const REACH := 3.0

var life: CityLife
var modes: PlayerModeSwitch
var client: GameClient
## Shows where a job leads; null without one (menu, tests).
var minimap: Minimap
var _hint: Label
var _answer: Label
var _left: float = 0.0
var _near: int = -1


func setup(
	p_life: CityLife, p_modes: PlayerModeSwitch, hud: CanvasLayer, p_client: GameClient
) -> void:
	life = p_life
	modes = p_modes
	client = p_client
	minimap = hud.get_node_or_null(^"Minimap") as Minimap
	_hint = WorkshopWidgets.label(hud, HINT, 7, WorkshopWidgets.TEXT, true)
	_hint.position = HINT_RECT.position
	_hint.size = HINT_RECT.size
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.visible = false
	_answer = WorkshopWidgets.label(hud, "", 7, WorkshopWidgets.TEXT, true)
	_answer.position = HINT_RECT.position + Vector2(0, -26)
	_answer.size = Vector2(HINT_RECT.size.x, 24)
	_answer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_answer.autowrap_mode = TextServer.AUTOWRAP_WORD
	_answer.visible = false
	client.taxi_answered.connect(_on_answer)
	client.rejected.connect(_on_rejected)


func _physics_process(delta: float) -> void:
	_near = -1 if MouseCapture.blocked(get_tree()) else nearest()
	_hint.visible = _near >= 0
	_left = maxf(_left - delta, 0.0)
	_answer.visible = _left > 0.0


func _unhandled_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo or k.physical_keycode != KEY_G or _near < 0:
		return
	var who := key_of(_near)
	if who.is_empty():
		return
	get_viewport().set_input_as_handled()
	client.request(
		func(id: int, player: String) -> Dictionary: return ResidentMessage.ask(id, player, who)
	)


## Key of the resident close to the player; "" without one.
func key() -> String:
	return key_of(nearest())


## Key (`bew:<id>`) of the citizen at list index [param index]; "" if invalid.
func key_of(index: int) -> String:
	if index < 0 or life == null or life.citizens == null:
		return ""
	var list := life.citizens.citizens
	if index >= list.size() or not is_instance_valid(list[index]):
		return ""
	var c := list[index]
	var id := c.brain.walker_id if c.brain != null else index
	return "bew:%d" % id


## Index of the figure nearest to the player on foot within [constant REACH]; -1 if none.
func nearest() -> int:
	var avatar := modes.avatar if modes != null else null
	if life == null or life.citizens == null or avatar == null or not avatar.visible:
		return -1
	if not avatar.is_inside_tree():
		return -1
	var best := -1
	var best_d := REACH
	var list := life.citizens.citizens
	for i: int in list.size():
		var c := list[i]
		if not is_instance_valid(c) or not c.visible:
			continue
		var d := (
			Vector2(
				c.global_position.x - avatar.global_position.x,
				c.global_position.z - avatar.global_position.z
			)
			. length()
		)
		if d <= best_d:
			best_d = d
			best = i
	return best


func _on_answer(msg: Dictionary) -> void:
	if str(msg["typ"]) == ResidentMessage.BEWOHNER_AUFTRAG:
		_on_job(msg)
	elif str(msg["typ"]) == ResidentMessage.BEWOHNER_ANTWORT:
		_answer.text = answer_text(msg)
		_left = SHOW_SECONDS


## A small job was taken or is over: text, and the way there on the minimap.
func _on_job(msg: Dictionary) -> void:
	_answer.text = job_text(msg)
	_left = SHOW_SECONDS
	if minimap != null:
		var there := msg.has("x") and msg.has("z")
		minimap.errand = Vector2(float(msg["x"]), float(msg["z"])) if there else Vector2.INF


## What is said, with the money booked.
static func job_text(msg: Dictionary) -> String:
	var money := int(msg["geld"])
	return str(msg["text"]) + ("" if money == 0 else " (%+d Gelt)" % money)


## "Name: what they are up to" plus the stage, or what they ask for; a new contact is
## announced.
static func answer_text(msg: Dictionary) -> String:
	var wish := str(msg.get("wunsch", ""))
	if not wish.is_empty():
		return "%s: %s" % [msg["name"], wish]
	var text := "%s %s. (%s)" % [msg["name"], msg["tut"], msg["wort"]]
	if int(msg["neu"]) == 1:
		text += " Neuer Kontakt."
	return text


func _on_rejected(code: String, text: String) -> void:
	if code == ResidentDesk.ERR:
		_answer.text = text
		_left = SHOW_SECONDS
