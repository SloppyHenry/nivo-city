class_name BuildPropsPanel
extends PanelContainer
## Properties on the right of the map editor: only open while something is selected.
## Title with ✕, a list of key/value rows and action buttons. ✕ or Esc closes it.

signal closed

var _title: Label
var _rows := GridContainer.new()
var _acts := HFlowContainer.new()
var _extra := VBoxContainer.new()


func _init() -> void:
	name = "Eigenschaften"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	add_child(col)
	var head := HBoxContainer.new()
	col.add_child(head)
	_title = BuildDockLayout.label(head, "", NeonMenuStyle.SIZE_ROW, NeonPalette.MOON, true)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.clip_text = true
	var x := BuildDockLayout.flat_icon(&"close", "Schließen (Esc)", Vector2(11.0, 11.0))
	x.name = "Schliessen"
	x.pressed.connect(close)
	head.add_child(x)
	col.add_child(NeonMenuStyle.divider())
	_rows.columns = 2
	_rows.add_theme_constant_override("h_separation", 6)
	_rows.add_theme_constant_override("v_separation", 1)
	col.add_child(_rows)
	_extra.add_theme_constant_override("separation", 2)
	col.add_child(_extra)
	_acts.add_theme_constant_override("h_separation", 3)
	_acts.add_theme_constant_override("v_separation", 3)
	col.add_child(_acts)


## Opens the panel: [param rows] = [[key, value], …], [param actions] = [[label, Callable], …];
## [param extra] (e.g. color swatches) sits between the rows and the actions.
func open(title: String, rows: Array, actions: Array, extra: Control = null) -> void:
	_title.text = title.to_upper()
	for c: Node in _rows.get_children() + _acts.get_children() + _extra.get_children():
		c.queue_free()
	if extra != null:
		_extra.add_child(extra)
	for r: Array in rows:
		BuildDockLayout.label(_rows, str(r[0]), NeonMenuStyle.SIZE_SMALL, NeonPalette.UI_TEXT_DIM)
		var v := BuildDockLayout.label(_rows, str(r[1]), NeonMenuStyle.SIZE_SMALL, NeonPalette.MOON)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for a: Array in actions:
		_acts.add_child(BuildDockLayout.chip(str(a[0]), false, a[1] as Callable))
	visible = true


## Closes the panel; true if it was open (Esc is used up then).
func close() -> bool:
	if not visible:
		return false
	visible = false
	closed.emit()
	return true
