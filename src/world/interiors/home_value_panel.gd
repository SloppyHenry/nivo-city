class_name HomeValuePanel
extends PanelContainer
## Home value in the furnishing editor: a pill "Wohnwert 37 · Bude" in the top bar opens a
## panel below it with the parts (variety, room, light, worth, visitors) as bars, the areas
## that are there or missing, the tips and the furnishing goals. Only shows what the server's
## rules (`einrichtung_wert.rs`) computed.

const WIDTH := 150.0

var pill: Button
var _col := VBoxContainer.new()
var _value: Dictionary = {}


## Puts the pill into [param row] (the top bar) and the panel under the bar in [param root].
func attach(root: Control, row: HBoxContainer, before: int) -> void:
	pill = BuildDockLayout.pill(&"info", "Wohnwert", false, toggle)
	pill.name = "Wohnwert"
	pill.tooltip_text = "Wohnwert: Teilwertungen, Tipps und Ziele"
	row.add_child(pill)
	row.move_child(pill, before)
	name = "WohnwertPanel"
	add_theme_stylebox_override("panel", NeonMenuStyle.panel(5.0))
	NeonMenuStyle.glass_panel(self)
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	offset_left = -WIDTH * 0.5
	offset_right = WIDTH * 0.5
	offset_top = BuildDockLayout.SIDE_TOP
	visible = false
	_col.add_theme_constant_override("separation", 2)
	add_child(_col)
	root.add_child(self)


func toggle() -> void:
	visible = not visible and not _value.is_empty()
	NeonMenuStyle.set_lit(pill, visible)


## Shows [param value] (`stand.wohnwert`); empty hides the pill.
func show_value(value: Dictionary) -> void:
	_value = value
	if pill == null:
		return
	pill.visible = not value.is_empty()
	if value.is_empty():
		visible = false
		return
	pill.text = "Wohnwert %d · %s" % [int(value["gesamt"]), str(value["stufe"])]
	for c: Node in _col.get_children():
		c.queue_free()
	_head(value)
	for part: Dictionary in value.get("teile", []):
		_bar(str(part["name"]), int(part["punkte"]), int(part["max"]))
	_areas(value.get("bereiche", []))
	for tip: Variant in value.get("tipps", []):
		_line("› " + str(tip), NeonPalette.NEON_ORANGE)
	for goal: Dictionary in value.get("ziele", []):
		var done := bool(goal["erreicht"])
		var text := (
			"%s %s (%s)"
			% ["✓" if done else "○", goal["name"], UiFormat.money(int(goal["belohnung"]))]
		)
		_line(text, NeonPalette.NEON_GREEN if done else NeonPalette.UI_TEXT_DIM)


func _head(value: Dictionary) -> void:
	var stars := float(value.get("sterne", 0.0))
	var text := "%d / 100 · %s" % [int(value["gesamt"]), value["stufe"]]
	if int(value.get("bewertungen", 0)) > 0:
		text += " · %.1f ★" % stars
	BuildDockLayout.label(_col, text, NeonMenuStyle.SIZE_ROW, NeonPalette.MOON, true)


func _bar(title: String, points: int, most: int) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	_col.add_child(row)
	var l := BuildDockLayout.label(row, title, NeonMenuStyle.SIZE_SMALL, NeonPalette.UI_TEXT_DIM)
	l.custom_minimum_size.x = 52.0
	var bar := ProgressBar.new()
	bar.max_value = maxi(most, 1)
	bar.value = points
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(60.0, 4.0)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_theme_stylebox_override("fill", NeonMenuStyle.panel(1.0))
	row.add_child(bar)
	BuildDockLayout.label(row, "%d/%d" % [points, most], NeonMenuStyle.SIZE_SMALL, NeonPalette.MOON)


func _areas(areas: Array) -> void:
	var names: Array[String] = []
	for a: Dictionary in areas:
		names.append(("✓ " if bool(a["da"]) else "✗ ") + str(a["name"]))
	if not names.is_empty():
		var l := _line(" ".join(names), NeonPalette.MOON)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD


func _line(text: String, col: Color) -> Label:
	var l := BuildDockLayout.label(_col, text, NeonMenuStyle.SIZE_SMALL, col)
	l.custom_minimum_size.x = WIDTH - 10.0
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l
