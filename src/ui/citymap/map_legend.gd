class_name MapLegend
extends PanelContainer
## Legend of the big city map: every kind of place with icon, name and number. A click or its
## digit hides it and shows it again; with a gamepad up and down choose, right switches.

signal changed

const ROW := 14.0
## Width of the legend and of the goal card below it.
const WIDTH := 122.0
const FONT_SIZE := 7

var _rows := VBoxContainer.new()
var _kinds: Array[StringName] = []
var _data: CityMapData = null
var _chosen := 0


func _init() -> void:
	name = "Legende"
	custom_minimum_size.x = WIDTH
	add_theme_stylebox_override("panel", CityMapBoard.panel())
	_rows.add_theme_constant_override("separation", 0)
	add_child(_rows)


## Fills the rows from [param data]; [param heading] is the title of the map.
func fill(data: CityMapData, heading: String) -> void:
	_data = data
	_kinds = MapPins.kinds_of(data)
	_chosen = clampi(_chosen, 0, maxi(0, _kinds.size() - 1))
	for c: Node in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	var title := HudParts.label(MapPalette.TEXT, 12, false, true)
	title.text = heading
	_rows.add_child(title)
	for i: int in _kinds.size():
		_rows.add_child(_row(i))
	if not _kinds.is_empty() and not PadMode.active():
		var hint := HudParts.label(MapPalette.TEXT_DIM, 6)
		hint.text = MapWords.of("filtern")
		_rows.add_child(hint)
	reset_size()


## Hides or shows the kind in row [param index]; false without such a row.
func toggle(index: int) -> bool:
	if index < 0 or index >= _kinds.size():
		return false
	MapPins.toggle(_kinds[index])
	_refresh()
	return true


## Moves the choice of the gamepad by [param step] rows.
func choose(step: int) -> void:
	if not _kinds.is_empty():
		_chosen = posmod(_chosen + step, _kinds.size())
		_refresh()


func toggle_chosen() -> void:
	toggle(_chosen)


func _refresh() -> void:
	for i: int in _kinds.size():
		var old := _rows.get_child(i + 1)
		_rows.remove_child(old)
		old.queue_free()
		var row := _row(i)
		_rows.add_child(row)
		_rows.move_child(row, i + 1)
	changed.emit()


func _row(index: int) -> Button:
	var kind := _kinds[index]
	var on: bool = not MapPins.hidden.get(kind, false)
	var look: Array = MapPins.KINDS[kind]
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.flat = not (PadMode.active() and index == _chosen)
	b.custom_minimum_size = Vector2(94.0, ROW)
	b.pressed.connect(func() -> void: toggle(index))
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.add_theme_constant_override("separation", 5)
	line.add_child(HudParts.icon(look[0], look[1] if on else MapPalette.OFF, 9.0))
	var word := HudParts.label(MapPalette.TEXT if on else MapPalette.OFF, FONT_SIZE, false, true)
	word.text = MapWords.of(str(kind))
	word.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(word)
	var number := HudParts.label(MapPalette.TEXT_DIM if on else MapPalette.OFF, FONT_SIZE)
	number.text = str(MapPins.count(_data, kind))
	line.add_child(number)
	b.add_child(line)
	return b
