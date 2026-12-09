class_name InventoryPanel
extends HudCard
## Key I shows the carried items from [member ClientState.life] (`inventar`). Display only:
## the server decides what is in the inventory.

const KEY := KEY_I
const TITLE := "INVENTAR  [I]"
const EMPTY := "(leer)"

var _life: Dictionary = {}


func _init() -> void:
	super("InventoryPanel", 240.0, 60.0)


func show_state(state: ClientState) -> void:
	_life = state.life
	label.text = text_for(_life)


func _unhandled_key_input(event: InputEvent) -> void:
	if HudCard.pressed(event, KEY):
		get_viewport().set_input_as_handled()
		visible = not visible


## The panel text for the section `leben`.
static func text_for(life: Dictionary) -> String:
	var lines := [TITLE]
	var items: Array = life.get("inventar", [])
	for item: Variant in items:
		var entry := item as Dictionary
		var title := str(entry.get("name", entry.get("id", "?")))
		lines.append("%2d × %s" % [int(entry.get("anzahl", 0)), title])
	if items.is_empty():
		lines.append(EMPTY)
	return "\n".join(lines)
