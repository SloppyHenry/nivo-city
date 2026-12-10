class_name OrderPanel
extends HudCard
## Key J: orders from NPC contacts (docs/concepts/INVENTORY_JOBS.md). 1–9 takes an offered
## order, Enter hands the taken one in, Backspace gives it up. Display and requests only: the
## server decides.

## A request for the server: (request id, player id) -> message.
signal requested(build: Callable)

const KEY := KEY_J
const TITLE := "AUFTRÄGE  [J]"

var _life: Dictionary = {}
var _note := ""


func _init() -> void:
	super("OrderPanel", 330.0, 60.0)


func show_state(state: ClientState) -> void:
	_life = state.life
	_note = ""
	label.text = text_for(_life, _note)


## A refusal of the server, shown below the orders.
func show_refusal(_code: String, text: String) -> void:
	_note = text
	label.text = text_for(_life, _note)


func _unhandled_key_input(event: InputEvent) -> void:
	if HudCard.pressed(event, KEY):
		get_viewport().set_input_as_handled()
		visible = not visible
		return
	if not visible:
		return
	var action := action_for(event, _life)
	if action.is_empty():
		return
	get_viewport().set_input_as_handled()
	requested.emit(
		func(id: int, player: String) -> Dictionary:
			return LifeMessage.npc_order(id, player, action[0], action[1])
	)


## [action, order] for a key press, [] if it means nothing here.
static func action_for(event: InputEvent, life: Dictionary) -> Array:
	var taken := life.get("npc_auftrag") is Dictionary
	if taken and HudCard.pressed(event, KEY_ENTER):
		return ["abgeben", ""]
	if taken and HudCard.pressed(event, KEY_BACKSPACE):
		return ["abbrechen", ""]
	var n := HudCard.digit(event)
	var offer: Array = life.get("npc_angebot", [])
	if taken or n == 0 or n > offer.size():
		return []
	return ["annehmen", str((offer[n - 1] as Dictionary).get("id", ""))]


static func text_for(life: Dictionary, note: String) -> String:
	var lines := [TITLE]
	var taken: Variant = life.get("npc_auftrag")
	var offer: Array = life.get("npc_angebot", [])
	if taken is Dictionary:
		var def := _def(offer, str(taken.get("id", "")))
		lines.append("> %s" % taken.get("titel", "?"))
		lines.append("  " + str(def.get("text", "")))
		lines.append("  Bringen: %s · %d CR" % [_items(def.get("braucht", [])), def.get("lohn", 0)])
		lines.append("  [Enter] abgeben  [⌫] aufgeben")
	else:
		for i: int in mini(offer.size(), 9):
			var def := offer[i] as Dictionary
			lines.append("%d %s · %d CR" % [i + 1, def.get("titel", "?"), def.get("lohn", 0)])
		if offer.is_empty():
			lines.append("Niemand hat gerade etwas für dich.")
	if not note.is_empty():
		lines.append("! " + note)
	return "\n".join(lines)


static func _def(offer: Array, id: String) -> Dictionary:
	for def: Variant in offer:
		if str((def as Dictionary).get("id", "")) == id:
			return def
	return {}


static func _items(list: Variant) -> String:
	var parts := []
	for item: Variant in list if list is Array else []:
		var entry := item as Dictionary
		var title := str(entry.get("name", entry.get("id", "?")))
		parts.append("%d× %s" % [int(entry.get("anzahl", 0)), title])
	return ", ".join(parts)
