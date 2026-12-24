class_name PadDock
extends GridContainer
## Controller HUD bottom right (docs/concepts/CONTROLLER.md): a D-pad cross with the windows it
## opens and the Start button. [HudView] shows it in pad mode in place of the mouse menu buttons.

const CELL := Vector2(48.0, 15.0)
const EDGE := 10.0
## [cell index in the 3×3 cross, button in Xbox names, label]; ↑ only with chat.
const ENTRIES := [
	[1, "↑", "Chat"],
	[3, "←", "Aufträge"],
	[5, "→", "Inventar"],
	[7, "↓", "Karte"],
	[8, "Start", "Pause"],
]

var _look: HudLook
var _keys: Array[Label] = []
var _family := -1
var _lamp: HudLamp


## [param chat]: the chat exists (multiplayer), so ↑ gets a cell.
func _init(look: HudLook, chat: bool) -> void:
	name = "PadDock"
	_look = look
	_lamp = HudLamp.new(look.alert, 5.0)
	columns = 3
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	add_theme_constant_override("h_separation", 2)
	add_theme_constant_override("v_separation", 2)
	anchor_left = 1.0
	anchor_right = 1.0
	anchor_top = 1.0
	anchor_bottom = 1.0
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_left = -EDGE
	offset_right = -EDGE
	offset_top = -EDGE
	offset_bottom = -EDGE
	var cells := {}
	for entry: Array in ENTRIES:
		if entry[2] != "Chat" or chat:
			cells[entry[0]] = entry
	for i: int in 9:
		add_child(_cell(cells.get(i, []), i == 4))


## Shows the blinking lamp at the orders cell while there are unseen offers.
func show_lamp(on: bool) -> void:
	_lamp.set_lit(on)


func _process(_delta: float) -> void:
	var shown := PadMode.family() * 100000 + PadBinds.revision
	if visible and shown != _family:
		_family = shown
		for key: Label in _keys:
			key.text = PadMode.text(str(key.get_meta(&"xbox")))


func _cell(entry: Array, centre: bool) -> Control:
	if entry.is_empty() and not centre:
		var gap := Control.new()
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		gap.custom_minimum_size = CELL
		return gap
	var chip := HudParts.glass(_look, NeonMenuStyle.RADIUS, Vector2(4, 1))
	chip.custom_minimum_size = CELL
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 3)
	chip.add_child(row)
	if centre:
		row.add_child(HudParts.dot(_look.dim, 4.0))
		return chip
	var key := HudParts.label(_look.text, HudParts.SIZE_SMALL, not _look.framed, true)
	key.set_meta(&"xbox", entry[1])
	key.text = str(entry[1])
	_keys.append(key)
	row.add_child(key)
	row.add_child(HudParts.label(_look.dim, HudParts.SIZE_SMALL - 1, not _look.framed))
	(row.get_child(1) as Label).text = str(entry[2])
	if entry[2] == "Aufträge":
		_lamp.custom_minimum_size = Vector2(5.0, 5.0)
		row.add_child(_lamp)
	return chip
