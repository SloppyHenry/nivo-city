class_name HudFramed
extends HudBody
## HUD styles NEON and GEDAEMPFT (docs/concepts/HUD.md): framed blocks in the corners. Profile
## top left, clock and money top right with the goal below, the running shift top centre.
## The two styles differ only in their [HudLook].

const PROFILE_WIDTH := 118.0
const SHIFT_WIDTH := 170.0
const GOAL_WIDTH := 128.0

var _look: HudLook
var _profile: PanelContainer
var _name: Label
var _rep: Array[Control] = []
var _standing: ProgressBar
var _standing_value: Label
var _street: ProgressBar
var _street_value: Label
var _clock: Label
var _cash: Label
var _bank: Label
var _goal_box: PanelContainer
var _goal: Label
var _shift_box: PanelContainer
var _shift_name: Label
var _shift_left: Label
var _shift_bar: ProgressBar


func _init(look: HudLook) -> void:
	super()
	name = "HudFramed"
	_look = look
	_build_profile()
	_build_right()
	_build_shift()


func show_info(info: Dictionary) -> void:
	visible = info.get("shown", false)
	if not visible:
		return
	_name.text = str(info["name"]).to_upper()
	for row: Control in _rep:
		row.visible = info["has_rep"]
	_standing.value = info["standing"] / 100.0
	_standing_value.text = str(info["standing"])
	_street.value = info["street"] / 100.0
	_street_value.text = str(info["street"])
	_clock.text = info["clock"]
	_cash.text = info["cash"]
	_bank.text = "" if info["bank"].is_empty() else "BANK " + info["bank"]
	_bank.visible = not _bank.text.is_empty()
	_goal.text = info["goal"]
	_goal_box.visible = not _goal.text.is_empty()
	_shift_box.visible = not str(info["shift"]).is_empty()
	_shift_name.text = "SCHICHT · " + str(info["shift"]).to_upper()
	_shift_left.text = info["shift_left"]
	_shift_bar.value = info["shift_progress"]


func _build_profile() -> void:
	_profile = HudParts.frame(_look, _look.profile)
	_profile.custom_minimum_size.x = PROFILE_WIDTH
	HudParts.pin(_profile, Control.PRESET_TOP_LEFT, Vector2(MARGIN, MARGIN))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	_name = HudParts.label(_look.text, HudParts.SIZE, false, true)
	box.add_child(_name)
	var standing := _meter("ANSEHEN", _look.standing)
	_standing = standing[1]
	_standing_value = standing[2]
	var street := _meter("STREET", _look.street)
	_street = street[1]
	_street_value = street[2]
	for row: Control in [standing[0], street[0]]:
		box.add_child(row)
		_rep.append(row)
	_profile.add_child(box)
	add_child(_profile)


## [row, bar, value label] for one reputation value.
func _meter(title: String, color: Color) -> Array:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var head := HudParts.label(_look.dim, HudParts.SIZE_SMALL)
	head.text = title
	head.custom_minimum_size.x = 34.0
	row.add_child(head)
	var bar := HudParts.bar(color)
	row.add_child(bar)
	var value := HudParts.label(_look.text, HudParts.SIZE_SMALL)
	value.custom_minimum_size.x = 14.0
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value)
	return [row, bar, value]


func _build_right() -> void:
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 4)
	HudParts.pin(column, Control.PRESET_TOP_RIGHT, Vector2(MARGIN, TOP_RIGHT))
	var wallet := HudParts.frame(_look, _look.wallet)
	wallet.size_flags_horizontal = Control.SIZE_SHRINK_END
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 0)
	_clock = HudParts.label(_look.text)
	_cash = HudParts.label(_look.money, HudParts.SIZE + 2, false, true)
	_bank = HudParts.label(_look.dim, HudParts.SIZE_SMALL)
	for line: Label in [_clock, _cash, _bank]:
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		lines.add_child(line)
	wallet.add_child(lines)
	column.add_child(wallet)
	_goal_box = HudParts.frame(_look, _look.goals)
	_goal_box.custom_minimum_size.x = GOAL_WIDTH
	var goal := VBoxContainer.new()
	goal.add_theme_constant_override("separation", 1)
	var head := HudParts.label(_look.dim, HudParts.SIZE_SMALL)
	head.text = "ZIEL"
	goal.add_child(head)
	_goal = HudParts.label(_look.text, HudParts.SIZE_SMALL + 1)
	_goal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	goal.add_child(_goal)
	_goal_box.add_child(goal)
	column.add_child(_goal_box)
	add_child(column)


func _build_shift() -> void:
	_shift_box = HudParts.frame(_look, _look.shift)
	_shift_box.custom_minimum_size.x = SHIFT_WIDTH
	HudParts.pin(_shift_box, Control.PRESET_CENTER_TOP, Vector2(0.0, MARGIN))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	var row := HBoxContainer.new()
	_shift_name = HudParts.label(_look.text, HudParts.SIZE_SMALL + 1, false, true)
	_shift_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_shift_name)
	_shift_left = HudParts.label(_look.text, HudParts.SIZE_SMALL + 1)
	row.add_child(_shift_left)
	box.add_child(row)
	_shift_bar = HudParts.bar(_look.shift if _look.glow > 0 else _look.standing)
	box.add_child(_shift_bar)
	_shift_box.add_child(box)
	add_child(_shift_box)
