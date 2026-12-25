class_name MapGoalCard
extends PanelContainer
## Card of the big city map, below the legend: the goal, what it costs or how long it takes.

const WIDTH := MapLegend.WIDTH

var _icon := UiIcon.new(&"flag", MapPalette.ROUTE, 11.0)
var _title := HudParts.label(MapPalette.TEXT, 8, false, true)
var _value := HudParts.label(MapPalette.TEXT, 8, false, true)
var _sub := HudParts.label(MapPalette.TEXT_DIM, 6)


func _init() -> void:
	name = "Zielkarte"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(WIDTH, 0)
	add_theme_stylebox_override("panel", CityMapBoard.panel())
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 1)
	add_child(column)
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 5)
	column.add_child(line)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.clip_text = true
	_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sub.custom_minimum_size.x = WIDTH - 14.0
	for part: Control in [_icon, _title, _value]:
		line.add_child(part)
	column.add_child(_sub)


## Shows [param title] with [param value] beside it and [param sub] below, in [param color].
func show_goal(title: String, value: String, sub: String, color: Color) -> void:
	_icon.tint = color
	_title.text = title
	_value.text = value
	_value.add_theme_color_override("font_color", color.lerp(MapPalette.TEXT, 0.45))
	_sub.text = sub
	_sub.visible = not sub.is_empty()
	reset_size()


## All words on the card (tests).
func words() -> String:
	return "%s %s %s" % [_title.text, _value.text, _sub.text]
