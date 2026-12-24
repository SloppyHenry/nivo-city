class_name LicenseDetail
extends PanelContainer
## Card next to the credits list: everything about the selected entry, with buttons for the
## source and the license link (browser) and the full license text.

signal text_wanted(title: String, references: Array)

const WIDTH := 158.0

var _entry: Dictionary = {}
var _values: Dictionary[String, Label] = {}
var _source: Button
var _license: Button
var _text: Button


func _init() -> void:
	custom_minimum_size.x = WIDTH
	add_theme_stylebox_override("panel", NeonMenuStyle.card(6.0))
	NeonMenuStyle.glass_panel(self, NeonMenuBg.Kind.CARD, NeonMenuStyle.RADIUS)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	add_child(col)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	var fields := VBoxContainer.new()
	fields.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fields.add_theme_constant_override("separation", 1)
	scroll.add_child(fields)
	_field(fields, "werk", "")
	_field(fields, "urheber", "Urheber")
	_field(fields, "lizenz", "Lizenz")
	_field(fields, "aenderungen", "Änderungen")
	_field(fields, "quelle", "Quelle")
	_source = _button(col, &"globe", "Quelle öffnen", func() -> void: _browse("quelle"))
	_license = _button(col, &"globe", "Lizenz öffnen", func() -> void: _browse("lizenz_url"))
	_text = _button(
		col,
		&"info",
		"Lizenztext lesen",
		func() -> void: text_wanted.emit(str(_entry["werk"]), _entry["texte"])
	)


## Caption (none for the title) and value; both hidden while the value is empty.
func _field(parent: Control, key: String, caption: String) -> void:
	var size_px := NeonMenuStyle.SIZE_SMALL if not caption.is_empty() else NeonMenuStyle.SIZE_ENTRY
	var value := Label.new()
	if not caption.is_empty():
		var head := Label.new()
		head.text = caption
		head.add_theme_font_size_override("font_size", NeonMenuStyle.SIZE_SMALL)
		head.add_theme_color_override("font_color", NeonMenuStyle.heading_color)
		parent.add_child(head)
		value.visibility_changed.connect(func() -> void: head.visible = value.visible)
	value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	value.add_theme_font_size_override("font_size", size_px)
	value.add_theme_color_override("font_color", NeonPalette.MOON)
	parent.add_child(value)
	_values[key] = value


func _button(parent: Control, icon: StringName, label: String, action: Callable) -> Button:
	var b := NeonMenuStyle.icon_button(icon, label)
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func show_entry(entry: Dictionary) -> void:
	_entry = entry
	for key: String in _values:
		_values[key].text = str(entry[key])
		_values[key].visible = not str(entry[key]).is_empty()
	_source.visible = _is_link("quelle")
	_license.visible = _is_link("lizenz_url")
	_text.visible = not (entry["texte"] as Array).is_empty()


## Visible buttons from top to bottom.
func buttons() -> Array[Button]:
	var out: Array[Button] = []
	for b: Button in [_source, _license, _text]:
		if b.visible:
			out.append(b)
	return out


## Left leads back to [param row]; up and down stay among the buttons.
func link_focus(row: Control) -> void:
	var list := buttons()
	for i: int in list.size():
		list[i].focus_neighbor_left = list[i].get_path_to(row)
		list[i].focus_neighbor_right = NodePath(".")
		list[i].focus_neighbor_top = list[i].get_path_to(list[maxi(i - 1, 0)])
		list[i].focus_neighbor_bottom = list[i].get_path_to(list[mini(i + 1, list.size() - 1)])


func _is_link(key: String) -> bool:
	return str(_entry[key]).begins_with("https://")


func _browse(key: String) -> void:
	OS.shell_open(str(_entry[key]))
