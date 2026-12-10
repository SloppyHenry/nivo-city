class_name HudPlain
extends HudBody
## HUD style SCHLICHT (docs/concepts/HUD.md): no frames and no bars, only small outlined text.
## Clock and money top right with two reputation numbers below, the goal top left, the
## running shift as one line with a hairline top centre.

const SHIFT_WIDTH := 120.0

var _look := HudLook.of(SettingsOptions.HudStyle.SCHLICHT)
var _clock: Label
var _cash: Label
var _rep: HBoxContainer
var _standing: Label
var _street: Label
var _goal_row: HBoxContainer
var _goal: Label
var _shift_box: VBoxContainer
var _shift: Label
var _shift_bar: ProgressBar


func _init() -> void:
	super()
	name = "HudPlain"
	_build_right()
	_build_goal()
	_build_shift()


func show_info(info: Dictionary) -> void:
	visible = info.get("shown", false)
	if not visible:
		return
	_clock.text = "%s · " % info["clock"]
	_cash.text = info["cash"]
	_rep.visible = info["has_rep"]
	_standing.text = str(info["standing"])
	_street.text = str(info["street"])
	_goal.text = info["goal"]
	_goal_row.visible = not _goal.text.is_empty()
	_shift_box.visible = not str(info["shift"]).is_empty()
	_shift.text = "%s · %s" % [info["shift"], info["shift_left"]]
	_shift_bar.value = info["shift_progress"]


func _build_right() -> void:
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 1)
	HudParts.pin(column, Control.PRESET_TOP_RIGHT, Vector2(MARGIN, TOP_RIGHT))
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 0)
	line.size_flags_horizontal = Control.SIZE_SHRINK_END
	_clock = HudParts.label(_look.text, HudParts.SIZE, true)
	_cash = HudParts.label(_look.money, HudParts.SIZE, true)
	line.add_child(_clock)
	line.add_child(_cash)
	column.add_child(line)
	_rep = HBoxContainer.new()
	_rep.add_theme_constant_override("separation", 3)
	_rep.size_flags_horizontal = Control.SIZE_SHRINK_END
	_standing = _number(_look.standing)
	_street = _number(_look.street)
	column.add_child(_rep)
	add_child(column)


## A coloured square and a dim number in the reputation row.
func _number(color: Color) -> Label:
	_rep.add_child(HudParts.dot(color))
	var value := HudParts.label(_look.dim, HudParts.SIZE_SMALL, true)
	value.custom_minimum_size.x = 14.0
	_rep.add_child(value)
	return value


func _build_goal() -> void:
	_goal_row = HBoxContainer.new()
	_goal_row.add_theme_constant_override("separation", 4)
	HudParts.pin(_goal_row, Control.PRESET_TOP_LEFT, Vector2(MARGIN, MARGIN))
	var edge := HudParts.dot(_look.goals, 1.0)
	edge.size_flags_vertical = Control.SIZE_FILL
	_goal_row.add_child(edge)
	_goal = HudParts.label(_look.text, HudParts.SIZE_SMALL, true)
	_goal_row.add_child(_goal)
	add_child(_goal_row)


func _build_shift() -> void:
	_shift_box = VBoxContainer.new()
	_shift_box.add_theme_constant_override("separation", 2)
	_shift_box.custom_minimum_size.x = SHIFT_WIDTH
	HudParts.pin(_shift_box, Control.PRESET_CENTER_TOP, Vector2(0.0, MARGIN))
	_shift = HudParts.label(_look.text, HudParts.SIZE_SMALL, true)
	_shift.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_shift_box.add_child(_shift)
	_shift_bar = HudParts.bar(_look.standing, 1.0)
	_shift_box.add_child(_shift_bar)
	add_child(_shift_box)
