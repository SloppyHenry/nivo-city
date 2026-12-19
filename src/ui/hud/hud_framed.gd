class_name HudFramed
extends HudBody
## All HUD styles (docs/concepts/HUD.md): rounded glass panels in the corners; SCHLICHT keeps
## the layout but draws no panels and outlines the text instead.
## Top left the profile card (avatar, name, reputation bar) with the money chips beside it; top
## right clock with date, place with coordinates and the active mission; bottom centre the
## hotbar with the first item stacks; bottom right the menu buttons. The minimap (bottom left)
## is its own node ([Minimap]). The styles differ only in their [HudLook].

const PROFILE_SIZE := Vector2(118.0, 36.0)
const AVATAR := 28.0
const CLOCK_WIDTH := 72.0
const MISSION_WIDTH := 112.0
const SLOT := 30.0
const BUTTON := 24.0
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
var _sun: NeonVectorIcon
var _clock: Label
var _date: Label
var _place: Label
var _coords: Label
var _mission_box: PanelContainer
var _mission_head: Label
var _goal: Label
var _shift_row: HBoxContainer
var _shift_name: Label
var _shift_left: Label
var _shift_bar: ProgressBar
var _slots: Array[Dictionary] = []


func _init(look: HudLook) -> void:
	super()
	name = "HudFramed"
	_look = look
	_build_profile()
	_build_chips()
	_build_right()
	_build_hotbar()
	_build_buttons()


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
	_clock.text = info["clock"]
	_date.text = info.get("date", "")
	_place.text = info.get("place", "")
	var shift := str(info["shift"])
	_goal.text = info["goal"]
	_goal.visible = not _goal.text.is_empty()
	_mission_head.text = (
		"Schicht" if not shift.is_empty() and _goal.text.is_empty() else "Aktive Mission"
	)
	_shift_row.visible = not shift.is_empty()
	_shift_bar.visible = _shift_row.visible
	_shift_name.text = shift
	_shift_left.text = info["shift_left"]
	_shift_bar.value = info["shift_progress"]
	_mission_box.visible = _goal.visible or _shift_row.visible
	_show_slots(info.get("slots", []))


func show_pose(pos: Vector2) -> void:
	_coords.text = coords_text(pos)


## "Ansehen 34 · Straßenruf 12", "" without reputation.
static func rep_text(info: Dictionary) -> String:
	if not info.get("has_rep", false):
		return ""
	return UiFormat.reputation(int(info["standing"]), int(info["street"]))


## "X: 124.5  Y: 78.2" for world xz [param pos].
static func coords_text(pos: Vector2) -> String:
	return "X: %.1f  Y: %.1f" % [pos.x, pos.y]


func _build_profile() -> void:
	var card := HudParts.glass(_look, _look.profile, 6, Vector2(4, 4))
	card.custom_minimum_size = PROFILE_SIZE
	HudParts.pin(card, Control.PRESET_TOP_LEFT, Vector2(EDGE, EDGE))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var avatar := HudParts.glass(_look, _look.profile, 4, Vector2(2, 2))
	avatar.custom_minimum_size = Vector2(AVATAR, AVATAR)
	avatar.add_child(HudParts.icon(&"user", _look.text, AVATAR - 6.0))
	row.add_child(avatar)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 1)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	_name = _label(_look.text, HudParts.SIZE + 1, false, true, true)
	_name.clip_text = true
	box.add_child(_name)
	_sub = _label(_look.dim, HudParts.SIZE_SMALL - 1, false, false, true)
	_sub.clip_text = true
	box.add_child(_sub)
	_standing = HudParts.bar(_look.profile)
	box.add_child(_standing)
	row.add_child(box)
	card.add_child(row)
	add_child(card)


func _build_chips() -> void:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	HudParts.pin(row, Control.PRESET_TOP_LEFT, Vector2(EDGE + PROFILE_SIZE.x + 8.0, EDGE))
	_cash = _chip(row, &"coins", _look.wallet, _look.money).get_meta(&"label")
	_bank_chip = _chip(row, &"home", _look.people, _look.people)
	_bank = _bank_chip.get_meta(&"label")
	add_child(row)


## A rounded chip with an icon and a value label (kept in meta `label`).
func _chip(parent: Control, id: StringName, edge: Color, color: Color) -> PanelContainer:
	var chip := HudParts.glass(_look, Color(edge, 0.55), 6, Vector2(6, 4))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.add_child(HudParts.icon(id, color, 11.0))
	var value := _label(color, HudParts.SIZE + 1, false, true)
	row.add_child(value)
	chip.add_child(row)
	chip.set_meta(&"label", value)
	parent.add_child(chip)
	return chip


func _build_right() -> void:
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 5)
	HudParts.pin(column, Control.PRESET_TOP_RIGHT, Vector2(EDGE, TOP_RIGHT))
	var clock := HudParts.glass(_look, Color(_look.profile, 0.5), 6, Vector2(6, 3))
	clock.custom_minimum_size.x = CLOCK_WIDTH
	clock.size_flags_horizontal = Control.SIZE_SHRINK_END
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	_sun = HudParts.icon(&"sun", _look.sun, 13.0)
	row.add_child(_sun)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", -1)
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_clock = _label(_look.text, HudParts.SIZE + 5, false, true)
	_date = _label(_look.text, HudParts.SIZE_SMALL - 1)
	for line: Label in [_clock, _date]:
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lines.add_child(line)
	row.add_child(lines)
	clock.add_child(row)
	column.add_child(clock)
	column.add_child(_place_card())
	column.add_child(_mission_card())
	add_child(column)


func _place_card() -> PanelContainer:
	var card := HudParts.glass(_look, Color(_look.profile, 0.5), 6, Vector2(6, 3))
	card.custom_minimum_size.x = CLOCK_WIDTH
	card.size_flags_horizontal = Control.SIZE_SHRINK_END
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	row.add_child(HudParts.icon(&"pin", _look.place, 10.0))
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 0)
	_place = _label(_look.text, HudParts.SIZE, false, false, true)
	_coords = _label(_look.dim, HudParts.SIZE_SMALL - 2)
	lines.add_child(_place)
	lines.add_child(_coords)
	row.add_child(lines)
	card.add_child(row)
	return card


func _mission_card() -> PanelContainer:
	_mission_box = HudParts.glass(_look, Color(_look.mission, 0.7), 6, Vector2(6, 4))
	_mission_box.custom_minimum_size.x = MISSION_WIDTH
	_mission_box.size_flags_horizontal = Control.SIZE_SHRINK_END
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 4)
	head.add_child(HudParts.icon(&"alert", _look.sun, 9.0))
	_mission_head = _label(
		_look.mission if _look.glow > 0 else _look.text, HudParts.SIZE, false, true, true
	)
	head.add_child(_mission_head)
	box.add_child(head)
	_goal = _label(_look.text, HudParts.SIZE_SMALL, false, false, true)
	_goal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_goal.custom_minimum_size.x = MISSION_WIDTH - 12.0
	box.add_child(_goal)
	_shift_row = HBoxContainer.new()
	_shift_row.add_theme_constant_override("separation", 3)
	_shift_name = _label(_look.text, HudParts.SIZE_SMALL, false, false, true)
	_shift_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shift_name.clip_text = true
	_shift_row.add_child(_shift_name)
	_shift_left = _label(_look.text, HudParts.SIZE_SMALL)
	_shift_row.add_child(_shift_left)
	_shift_row.add_child(HudParts.icon(&"chevron_r", _look.text, 7.0))
	box.add_child(_shift_row)
	_shift_bar = HudParts.bar(_look.shift if _look.glow > 0 else _look.standing, 2.0)
	box.add_child(_shift_bar)
	_mission_box.add_child(box)
	return _mission_box


func _build_hotbar() -> void:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 3)
	_pin_bottom(row, 0.5, -EDGE)
	for i: int in HudInfo.SLOTS:
		var slot := HudParts.glass(_look, _look.tile, 5, Vector2(2, 1))
		slot.custom_minimum_size = Vector2(SLOT, SLOT)
		var layer := Control.new()
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var number := _label(_look.text, HudParts.SIZE_SMALL - 1, false, true)
		number.text = str(i + 1)
		number.position = Vector2(1, -1)
		layer.add_child(number)
		var item := ItemThumb.new("", "", 16.0)
		item.position = Vector2(5, 6)
		item.size = Vector2(16, 16)
		layer.add_child(item)
		var count := _label(_look.text, HudParts.SIZE_SMALL - 2)
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		count.position = Vector2(0, 17)
		count.size = Vector2(SLOT - 5.0, 8)
		layer.add_child(count)
		slot.add_child(layer)
		row.add_child(slot)
		_slots.append({"slot": slot, "item": item, "count": count, "number": number})
	add_child(row)


func _show_slots(list: Array) -> void:
	for i: int in _slots.size():
		var parts: Dictionary = _slots[i]
		var filled := i < list.size()
		var edge := _look.active if i == 0 and filled else _look.tile
		var slot: PanelContainer = parts["slot"]
		slot.add_theme_stylebox_override("panel", HudParts.glass_box(_look, edge, 5, Vector2(2, 1)))
		HudSheen.attach(slot, edge, 5, _look.glow > 0)
		slot.tooltip_text = str(list[i]["name"]) if filled else ""
		var thumb := parts["item"] as ItemThumb
		thumb.visible = filled
		if filled:
			thumb.set_item(str(list[i].get("id", "")))
		var count: int = list[i]["count"] if filled else 0
		(parts["count"] as Label).text = "×%d" % count if count > 1 else ""
		(parts["number"] as Label).modulate.a = 1.0 if filled else 0.5


func _build_buttons() -> void:
	var row := HBoxContainer.new()
	row.name = HudView.MENU_BUTTONS
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 4)
	_pin_bottom(row, 1.0, -EDGE)
	var idle := HudParts.glass_box(_look, _look.tile, 5, Vector2.ZERO)
	var hover := HudParts.glass_box(_look, NeonPalette.NEON_CYAN, 5, Vector2.ZERO)
	var active := HudParts.glass_box(_look, _look.active, 5, Vector2.ZERO)
	for entry: Array in BUTTONS:
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = str(entry[3])
		b.custom_minimum_size = Vector2(BUTTON, BUTTON)
		HudSheen.attach(b, _look.tile, 5, _look.glow > 0)
		b.add_theme_stylebox_override("normal", idle)
		b.add_theme_stylebox_override("hover", hover)
		b.add_theme_stylebox_override("pressed", active)
		b.add_theme_stylebox_override("focus", hover)
		var icon := HudParts.icon(entry[0] as StringName, _look.text, 13.0)
		icon.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		b.add_child(icon)
		var tag := HudParts.label(NeonPalette.WINDOW_CREAM, 5, true, true)
		tag.text = str(entry[2])
		tag.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		tag.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		tag.offset_right = -1.5
		tag.offset_top = 0.0
		b.add_child(tag)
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


## A label; outlined when the style has no panels.
func _label(
	color: Color, size := HudParts.SIZE, _outline := false, medium := false, sans := false
) -> Label:
	return HudParts.label(color, size, not _look.framed, medium, sans)
