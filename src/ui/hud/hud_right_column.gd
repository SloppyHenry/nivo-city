class_name HudRightColumn
extends VBoxContainer
## Right column of [HudFramed]: clock with date and sky symbol, place with coordinates, the
## running mission or shift and the route. All boxes share one width, so their edges line up;
## mission and route are only there while there is something to show.

const WIDTH := 120.0

## Lower edge of the column on screen in UI pixels; cards on the right open below it ([HudCard]).
static var bottom := 0.0

var _look: HudLook
var _sun: UiIcon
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
var _navi_card: PanelContainer
var _navi: Label


func _init(look: HudLook) -> void:
	name = "RightColumn"
	_look = look
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 5)
	custom_minimum_size.x = WIDTH
	add_child(_clock_card())
	add_child(_place_card())
	add_child(_mission_card())
	add_child(_route_card())


## Shows [param info] (see [method HudInfo.of]).
func show_info(info: Dictionary) -> void:
	_clock.text = info["clock"]
	_show_sky(StringName(info.get("sky", &"sun")))
	_date.text = info.get("date", "")
	_place.text = info.get("place", "")
	var shift := str(info["shift"])
	_goal.text = info["goal"]
	_goal.visible = not _goal.text.is_empty()
	_mission_head.text = "Aktive Mission" if _goal.visible else "Schicht"
	_shift_row.visible = not shift.is_empty()
	_shift_bar.visible = _shift_row.visible
	_shift_name.text = shift
	_shift_left.text = info["shift_left"]
	_shift_bar.value = info["shift_progress"]
	_mission_box.visible = _goal.visible or _shift_row.visible
	_navi.text = str(info.get("navi", ""))
	_navi_card.visible = not _navi.text.is_empty()


## The visible boxes only: the column itself never shrinks when a box disappears.
func _process(_delta: float) -> void:
	bottom = position.y + get_combined_minimum_size().y


func show_pose(pos: Vector2) -> void:
	_coords.text = coords_text(pos)


## "X: 124.5  Y: 78.2" for world xz [param pos].
static func coords_text(pos: Vector2) -> String:
	return "X: %.1f  Y: %.1f" % [pos.x, pos.y]


## The clock's symbol: sun or moon by the hour, cloud, rain or snow by the weather.
func _show_sky(id: StringName) -> void:
	var color := _look.text
	if id == &"sun":
		color = _look.alert
	elif id == &"moon":
		color = NeonPalette.MOON
	_sun.set_icon(id, color)


func _clock_card() -> PanelContainer:
	var clock := HudParts.glass(_look, NeonMenuStyle.RADIUS_WINDOW, Vector2(6, 3))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	_sun = HudParts.icon(&"sun", _look.alert, 13.0)
	row.add_child(_sun)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", -1)
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_clock = _label(_look.text, HudParts.SIZE + 5, true)
	_date = _label(_look.text, HudParts.SIZE_SMALL - 1)
	for line: Label in [_clock, _date]:
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lines.add_child(line)
	row.add_child(lines)
	clock.add_child(row)
	return clock


func _place_card() -> PanelContainer:
	var card := HudParts.glass(_look, NeonMenuStyle.RADIUS_WINDOW, Vector2(6, 3))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	row.add_child(HudParts.icon(&"pin", _look.icon, 10.0))
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 0)
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_place = _label(_look.text, HudParts.SIZE)
	_coords = _label(_look.dim, HudParts.SIZE_SMALL - 2)
	for line: Label in [_place, _coords]:
		line.clip_text = true
	lines.add_child(_place)
	lines.add_child(_coords)
	row.add_child(lines)
	card.add_child(row)
	return card


func _mission_card() -> PanelContainer:
	_mission_box = HudParts.glass(_look, NeonMenuStyle.RADIUS_WINDOW, Vector2(6, 4))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 4)
	head.add_child(HudParts.icon(&"alert", _look.alert, 9.0))
	_mission_head = _label(_look.text, HudParts.SIZE, true)
	head.add_child(_mission_head)
	box.add_child(head)
	_goal = _label(_look.text, HudParts.SIZE_SMALL)
	_goal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_goal.custom_minimum_size.x = WIDTH - 12.0
	box.add_child(_goal)
	_shift_row = HBoxContainer.new()
	_shift_row.add_theme_constant_override("separation", 3)
	_shift_name = _label(_look.text, HudParts.SIZE_SMALL)
	_shift_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shift_name.clip_text = true
	_shift_row.add_child(_shift_name)
	_shift_left = _label(_look.text, HudParts.SIZE_SMALL)
	_shift_row.add_child(_shift_left)
	_shift_row.add_child(HudParts.icon(&"chevron_r", _look.text, 7.0))
	box.add_child(_shift_row)
	_shift_bar = HudParts.bar(NeonMenuStyle.accent, 2.0)
	box.add_child(_shift_bar)
	_mission_box.add_child(box)
	return _mission_box


## Route to the navigation goal; only while navigating.
func _route_card() -> PanelContainer:
	_navi_card = HudParts.glass(_look, NeonMenuStyle.RADIUS_WINDOW, Vector2(6, 3))
	_navi_card.visible = false
	_navi = _label(_look.text, HudParts.SIZE_SMALL)
	_navi.clip_text = true
	_navi_card.add_child(_navi)
	return _navi_card


## A label; outlined when the style has no panels.
func _label(color: Color, size := HudParts.SIZE, medium := false) -> Label:
	return HudParts.label(color, size, not _look.framed, medium)
