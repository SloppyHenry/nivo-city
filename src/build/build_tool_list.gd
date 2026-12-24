class_name BuildToolList
extends VBoxContainer
## Tool rail of the map editor: one square icon button per tool, the name and the key
## as tooltip, the digit small in the corner. Entries come from [constant BuildDock.TOOLS];
## a new group number starts a new block (thin line between). Lies in a glass panel.

signal tool_pressed(id: StringName)

## Buttons by tool id (the gamepad cycle skips disabled ones).
var buttons := {}
var _names := {}


func _init(tools: Array) -> void:
	name = "Werkzeuge"
	add_theme_constant_override("separation", 2)
	var group := -1
	for i: int in tools.size():
		var t: Array = tools[i]
		var id: StringName = t[0]
		if group >= 0 and int(t[3]) != group:
			BuildDockLayout.hline(self)
		group = int(t[3])
		_names[id] = str(t[1])
		var b := _button(id, t[2] as StringName, _key_of(id, i))
		add_child(b)
		buttons[id] = b


## Key of a tool beyond the ten digits.
const EXTRA_KEYS := {&"metro": "L", &"demolish": "X"}


## Digit shown for the [param index]-th tool: 1…9, then 0; "" beyond ten.
static func key_label(index: int) -> String:
	return str((index + 1) % 10) if index < 10 else ""


static func _key_of(id: StringName, index: int) -> String:
	return str(EXTRA_KEYS.get(id, key_label(index)))


func _button(id: StringName, icon: StringName, key: String) -> Button:
	var b := BuildDockLayout.square(
		icon, _tip(id, key), false, func() -> void: tool_pressed.emit(id), BuildDockLayout.RAIL_BTN
	)
	b.name = str(id)
	if not key.is_empty():
		var k := BuildDockLayout.label(b, key, 5, Color(NeonPalette.MOON, 0.7))
		k.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		k.offset_left = -5.0
		k.offset_top = -7.0
		k.offset_right = -1.0
		k.offset_bottom = 1.0
	return b


func _tip(id: StringName, key: String) -> String:
	return "%s (%s)" % [_names[id], key] if not key.is_empty() else str(_names[id])


## Lights the button of [param id], dims the others.
func select(id: StringName) -> void:
	for k: StringName in buttons:
		NeonMenuStyle.set_lit(buttons[k] as Button, k == id)


## Enables or disables a tool (planned tools wait for their bar).
func set_enabled(id: StringName, on: bool) -> void:
	var b := buttons.get(id) as Button
	if b == null:
		return
	b.disabled = not on
	b.modulate.a = 1.0 if on else 0.35
	var key := _key_of(id, buttons.keys().find(id))
	b.tooltip_text = _tip(id, key) + ("" if on else " – folgt")


## Shrinks the buttons so the rail fits into [param height] (Steam Deck: large scale, many
## tools); back to full size when there is room.
func fit(height: float) -> void:
	var n := buttons.size()
	var lines := get_child_count() - n
	var gaps := float(get_child_count() - 1) * 2.0 + float(lines)
	var side := clampf((height - gaps) / maxf(1.0, float(n)), 10.0, BuildDockLayout.RAIL_BTN)
	add_theme_constant_override("separation", 2 if side >= BuildDockLayout.RAIL_BTN else 1)
	for b: Button in buttons.values():
		b.custom_minimum_size = Vector2(side, side)
