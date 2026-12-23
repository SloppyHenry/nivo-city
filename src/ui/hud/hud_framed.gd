class_name HudFramed
extends HudBody
## All HUD styles (docs/concepts/HUD.md): rounded glass panels in the corners; SCHLICHT keeps
## the layout but draws no panels and outlines the text instead.
## Top left the profile card (avatar, name, reputation bar) with the money chips beside it; top
## right clock with date, place with coordinates and the active mission; bottom centre the
## hotbar with the first item stacks; bottom right the menu buttons. The minimap (bottom left)
## is its own node ([Minimap]). The styles differ only in their [HudLook].

const PROFILE_SIZE := Vector2(150.0, 36.0)
const AVATAR := 28.0
const SLOT := 30.0
## Free of the menu buttons and of the taller [PadDock], from the bottom edge.
const ABOVE_BUTTONS := 65.0
## (icon, key, key_label, tooltip) of the menu buttons bottom right.
const BUTTONS := [
	[&"orders", KEY_J, "J", "Aufträge (J)"],
	[&"bag", KEY_I, "I", "Inventar (I)"],
	[&"gear", KEY_O, "O", "Einstellungen (O)"],
	[&"menu", KEY_ESCAPE, "Esc", "Pause (Esc)"],
]

var _look: HudLook
var _name: Label
var _sub: Label
var _standing: ProgressBar
var _cash: Label
var _bank_chip: PanelContainer
var _bank: Label
var _right: HudRightColumn
var _lamp: HudLamp
var _battery_chip: PanelContainer
var _battery: Label
var _slots: Array[Dictionary] = []


func _init(look: HudLook) -> void:
	super()
	name = "HudFramed"
	_look = look
	_build_profile()
	_build_chips()
	_right = HudRightColumn.new(look)
	HudParts.pin(_right, Control.PRESET_TOP_RIGHT, Vector2(EDGE, EDGE))
	add_child(_right)
	_build_hotbar()
	_build_buttons()
	_build_battery()


func show_info(info: Dictionary) -> void:
	visible = info.get("shown", false)
	if not visible:
		return
	_name.text = str(info["name"])
	_sub.text = rep_text(info)
	_sub.visible = not _sub.text.is_empty()
	_standing.value = info["standing"] / 100.0
	_standing.visible = info["has_rep"]
	_cash.text = info["cash"]
	_bank.text = info["bank"]
	_bank_chip.visible = not _bank.text.is_empty()
	_right.show_info(info)
	_lamp.set_lit(bool(info.get("lamp", false)))
	_battery.text = str(info.get("car", ""))
	_battery_chip.visible = bool(info.get("driving", false)) and not _battery.text.is_empty()
	_show_slots(info.get("slots", []))


func show_pose(pos: Vector2) -> void:
	_right.show_pose(pos)


## "Ansehen 34 · Straßenruf 12", "" without reputation.
static func rep_text(info: Dictionary) -> String:
	if not info.get("has_rep", false):
		return ""
	return UiFormat.reputation(int(info["standing"]), int(info["street"]))


func _build_profile() -> void:
	var card := HudParts.glass(_look, NeonMenuStyle.RADIUS_WINDOW, Vector2(4, 4))
	card.custom_minimum_size = PROFILE_SIZE
	HudParts.pin(card, Control.PRESET_TOP_LEFT, Vector2(EDGE, EDGE))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var avatar := HudParts.glass(_look, int(AVATAR * 0.5), Vector2(6, 6))
	avatar.custom_minimum_size = Vector2(AVATAR, AVATAR)
	avatar.add_child(HudParts.icon(&"user", _look.icon, AVATAR - 12.0))
	row.add_child(avatar)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 1)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	_name = _label(_look.text, HudParts.SIZE + 1, true)
	_name.clip_text = true
	box.add_child(_name)
	_sub = _label(_look.dim, HudParts.SIZE_SMALL - 1)
	_sub.clip_text = true
	box.add_child(_sub)
	_standing = HudParts.bar(_look.standing)
	box.add_child(_standing)
	row.add_child(box)
	card.add_child(row)
	add_child(card)


func _build_chips() -> void:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	HudParts.pin(row, Control.PRESET_TOP_LEFT, Vector2(EDGE + PROFILE_SIZE.x + 8.0, EDGE))
	_cash = _chip(row, &"coins", _look.money).get_meta(&"label")
	_bank_chip = _chip(row, &"bank", _look.text)
	_bank = _bank_chip.get_meta(&"label")
	add_child(row)


## A rounded chip with an icon and a value label (kept in meta `label`).
func _chip(parent: Control, id: StringName, color: Color) -> PanelContainer:
	var chip := HudParts.glass(_look, NeonMenuStyle.RADIUS_WINDOW, Vector2(6, 4))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.add_child(HudParts.icon(id, color, 11.0))
	var value := _label(color, HudParts.SIZE + 1, true)
	row.add_child(value)
	chip.add_child(row)
	chip.set_meta(&"label", value)
	parent.add_child(chip)
	return chip


## Battery and range of the car, bottom right above the menu buttons; only while driving.
## (The space above the hotbar belongs to the key hints, [HudHint].)
func _build_battery() -> void:
	_battery_chip = HudParts.glass(_look, NeonMenuStyle.RADIUS_WINDOW, Vector2(6, 3))
	_battery_chip.visible = false
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.add_child(HudParts.icon(&"battery", _look.icon, 12.0))
	_battery = _label(_look.text, HudParts.SIZE_SMALL)
	row.add_child(_battery)
	_battery_chip.add_child(row)
	_pin_bottom(_battery_chip, 1.0, -ABOVE_BUTTONS)
	add_child(_battery_chip)


func _build_hotbar() -> void:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 3)
	_pin_bottom(row, 0.5, -EDGE)
	for i: int in HudInfo.SLOTS:
		var slot := HudParts.glass(_look, NeonMenuStyle.RADIUS, Vector2.ZERO)
		slot.custom_minimum_size = Vector2(SLOT, SLOT)
		var layer := Control.new()
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var number := _label(_look.dim, HudParts.SIZE_SMALL - 2, true)
		number.text = str(i + 1)
		number.position = Vector2(3.5, 1.0)
		layer.add_child(number)
		var item := ItemThumb.new("", "", 16.0)
		item.size = Vector2(16, 16)
		item.position = Vector2(SLOT - 16.0, SLOT - 16.0) * 0.5
		layer.add_child(item)
		var count := _label(_look.text, HudParts.SIZE_SMALL - 2, true)
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_pin_tag(count)
		count.offset_right = -3.5
		layer.add_child(count)
		slot.add_child(layer)
		row.add_child(slot)
		_slots.append({"slot": slot, "item": item, "count": count, "number": number})
	add_child(row)


func _show_slots(list: Array) -> void:
	for i: int in _slots.size():
		var parts: Dictionary = _slots[i]
		var filled := i < list.size()
		var slot: PanelContainer = parts["slot"]
		(slot.get_node("NeonMenuBg") as NeonMenuBg).kind = (
			NeonMenuBg.Kind.SELECTED if i == 0 and filled else _look.kind
		)
		slot.tooltip_text = str(list[i]["name"]) if filled else ""
		var thumb := parts["item"] as ItemThumb
		thumb.visible = filled
		if filled:
			thumb.set_item(str(list[i].get("id", "")))
		var count: int = list[i]["count"] if filled else 0
		(parts["count"] as Label).text = "×%d" % count if count > 1 else ""
		(parts["number"] as Label).modulate.a = 1.0 if filled else 0.7


func _build_buttons() -> void:
	var row := HBoxContainer.new()
	row.name = HudView.MENU_BUTTONS
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 3)
	_pin_bottom(row, 1.0, -EDGE)
	for entry: Array in BUTTONS:
		var b := HudParts.icon_button(entry[0] as StringName, _look.text, SLOT, 13.0)
		b.tooltip_text = str(entry[3])
		# The symbol above, its key centred below, like the slots of the hotbar in height.
		var symbol := b.get_node("Icon") as Control
		symbol.offset_top -= 4.0
		symbol.offset_bottom -= 4.0
		var tag := _label(_look.dim, HudParts.SIZE_SMALL - 2, true)
		tag.text = str(entry[2])
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_pin_tag(tag)
		b.add_child(tag)
		if entry[1] == OrderPanel.KEY:
			_lamp = HudLamp.new(_look.alert, 5.0)
			_lamp.position = Vector2(SLOT - 8.5, 3.5)
			b.add_child(_lamp)
		b.pressed.connect(press_key.bind(int(entry[1])))
		row.add_child(b)
	add_child(row)


## Sends a press and release of [param key], so a button does what its key does.
static func press_key(key: int) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key as Key
		event.physical_keycode = key as Key
		event.pressed = down
		Input.parse_input_event(event)


## Anchors [param node] to the bottom edge at [param x] (0 left, 0.5 centre, 1 right),
## [param y] pixels from the bottom; it grows away from the anchor.
func _pin_bottom(node: Control, x: float, y: float) -> void:
	node.anchor_left = x
	node.anchor_right = x
	node.anchor_top = 1.0
	node.anchor_bottom = 1.0
	node.grow_vertical = Control.GROW_DIRECTION_BEGIN
	if x >= 1.0:
		node.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		node.offset_left = -EDGE
	elif x > 0.0:
		node.grow_horizontal = Control.GROW_DIRECTION_BOTH
	node.offset_right = node.offset_left
	node.offset_top = y
	node.offset_bottom = y


## Small line of text along the lower edge of a slot or button.
static func _pin_tag(tag: Label) -> void:
	tag.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	tag.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	tag.offset_top = -10.0
	tag.offset_bottom = -1.0


## A label; outlined when the style has no panels.
func _label(color: Color, size := HudParts.SIZE, medium := false) -> Label:
	return HudParts.label(color, size, not _look.framed, medium)
