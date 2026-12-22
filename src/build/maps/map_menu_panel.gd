class_name MapMenuPanel
extends PanelContainer
## Shared layout of the map menu: list, preview, info and buttons.
## The actions live in [MapMenu]; this panel only knows the presentation.

const FONT_SIZE := 8
const BUILTIN_NAME := "Nivo (mitgeliefert)"
const HINT_READY := "Karte wählen. M oder Esc schließt das Menü."

var session: MapSession

var _list: ItemList
var _preview: TextureRect
var _info: Label
var _hint: Label
var _input: LineEdit
var _yes: Button
var _no: Button
var _buttons: Dictionary = {}
var _placeholder: ImageTexture
var _builtin_icon: ImageTexture
var _entries: Array[Dictionary] = []


func _ready() -> void:
	theme = UiTheme.build()
	name = "MapMenu"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(520.0, 290.0)
	add_theme_stylebox_override(&"panel", NeonMenuStyle.panel(10.0))
	NeonMenuStyle.glass_panel(self)
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_placeholder = ImageTexture.create_from_image(_placeholder_image())
	var box := VBoxContainer.new()
	box.name = "Inhalt"
	box.add_theme_constant_override("separation", 6)
	add_child(box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	box.add_child(head)
	head.add_child(NeonMenuIcon.new(&"map", NeonMenuStyle.heading_color, 12.0))
	var title := _label(head, "Titel", "Karten verwalten")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override(&"font_size", NeonMenuStyle.SIZE_TITLE)
	title.add_theme_color_override("font_color", NeonPalette.MOON)
	if UiFonts.sans_medium() != null:
		title.add_theme_font_override(&"font", UiFonts.sans_medium())
	var hints := HintBar.new(6, 7)
	hints.set_hints([["M / Esc", "Schließen"]], [["B", "Schließen"]])
	head.add_child(hints)
	box.add_child(NeonMenuStyle.divider())
	var main := HBoxContainer.new()
	main.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main.add_theme_constant_override("separation", 10)
	box.add_child(main)
	_build_left(main)
	_build_right(main)


func _build_left(parent: Node) -> void:
	var col := VBoxContainer.new()
	col.custom_minimum_size.x = 165.0
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 4)
	parent.add_child(col)
	_list = ItemList.new()
	_list.name = "ListeKarten"
	_list.custom_minimum_size = Vector2(165.0, 210.0)
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.fixed_icon_size = Vector2i(32, 20)
	_list.add_theme_font_size_override(&"font_size", FONT_SIZE)
	_list.item_selected.connect(_on_selected)
	col.add_child(_list)
	_hint = _label(col, "Hinweis", HINT_READY)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)
	_hint.custom_minimum_size = Vector2(165.0, 24.0)


func _build_right(parent: Node) -> void:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 4)
	parent.add_child(col)
	var frame := PanelContainer.new()
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.add_theme_stylebox_override("panel", NeonMenuStyle.card(4.0))
	col.add_child(frame)
	_preview = TextureRect.new()
	_preview.name = "Vorschau"
	_preview.custom_minimum_size = Vector2(320.0, 175.0)
	_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	frame.add_child(_preview)
	_info = _label(col, "Info", "")
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_input = _line(col, "EingabeName")
	_input.visible = false
	var confirm := HBoxContainer.new()
	confirm.add_theme_constant_override("separation", 4)
	col.add_child(confirm)
	_yes = _button(confirm, "BtnJa", "Ja", Callable())
	_no = _button(confirm, "BtnNein", "Nein", Callable())
	_confirm_visible(false)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	col.add_child(row)
	var more := HBoxContainer.new()
	more.add_theme_constant_override("separation", 4)
	col.add_child(more)
	_button(row, "BtnLaden", "Laden", Callable())
	_button(row, "BtnNeu", "Neu …", Callable())
	_button(row, "BtnSpeichern", "Speichern", Callable())
	_button(row, "BtnSaveAs", "Speichern unter …", Callable())
	_button(more, "BtnUmbenennen", "Umbenennen …", Callable())
	_button(more, "BtnLoeschen", "Löschen …", Callable())
	_button(more, "BtnAutosave", "Autosave laden", Callable())
	_button(more, "BtnExport", "Exportieren", Callable())
	_button(more, "BtnSchliessen", "Schließen", Callable())


func _label(parent: Node, node_name: String, text: String) -> Label:
	var l := Label.new()
	l.name = node_name
	l.text = text
	l.add_theme_font_size_override(&"font_size", FONT_SIZE)
	parent.add_child(l)
	return l


func _line(parent: Node, node_name: String) -> LineEdit:
	var line := LineEdit.new()
	line.name = node_name
	line.add_theme_font_size_override(&"font_size", FONT_SIZE)
	line.custom_minimum_size = Vector2(220.0, 0.0)
	parent.add_child(line)
	return line


func _button(parent: Node, node_name: String, label: String, cb: Callable) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = label
	NeonMenuStyle.style_button(b, node_name == "BtnLaden" or node_name == "BtnJa")
	b.add_theme_font_size_override(&"font_size", FONT_SIZE)
	if cb.is_valid():
		b.pressed.connect(cb)
	_buttons[node_name] = b
	parent.add_child(b)
	return b


func _confirm_visible(on: bool) -> void:
	_yes.visible = on
	_no.visible = on


func _set_enabled(node_name: String, on: bool) -> void:
	var b: Button = _buttons.get(node_name) as Button
	if b != null:
		b.disabled = not on


## Opens the menu and selects the current map.
func open() -> void:
	visible = true
	refresh()
	_recenter.call_deferred()
	_focus.call_deferred()


func _focus() -> void:
	var liste: Control = _list
	var first: Control = _buttons.get(&"BtnLaden") as Control
	if liste != null:
		liste.focus_mode = Control.FOCUS_ALL
		liste.grab_focus()
	if first != null:
		first.focus_mode = Control.FOCUS_ALL
		BuildPad.focus_first(self)


func _recenter() -> void:
	size = Vector2.ZERO
	set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)


func refresh() -> void:
	var wanted := "" if session == null else session.map_id
	_entries.clear()
	var builtin := {"id": "", "name": BUILTIN_NAME, "ok": true, "error": "", "modified": 0}
	_entries.append(builtin)
	for e: Dictionary in MapLibrary.list():
		_entries.append(e)
	_list.clear()
	for i: int in _entries.size():
		var e: Dictionary = _entries[i]
		_list.add_item(str(e["name"]), _icon(e))
		_list.set_item_tooltip(i, _tooltip(e))
		if not bool(e["ok"]):
			_list.set_item_custom_fg_color(i, NeonPalette.UI_TEXT_DIM)
		if str(e["id"]) == wanted and not wanted.is_empty():
			_list.select(i)
	if _list.get_selected_items().is_empty():
		_list.select(0)
	_on_selected(0)


func _icon(entry: Dictionary) -> Texture2D:
	if entry["id"] == "":
		if _builtin_icon == null:
			var map := MapStore.load_map(MapSource.NEONTAL_DIR)
			if map != null:
				_builtin_icon = ImageTexture.create_from_image(
					MapPreview.render(map, Vector2i(768, 480))
				)
		return _builtin_icon if _builtin_icon != null else _placeholder
	var img := MapPreview.load_image(MapLibrary.user_dir(str(entry["id"])))
	return ImageTexture.create_from_image(img) if img != null else _placeholder


func _tooltip(entry: Dictionary) -> String:
	if not bool(entry["ok"]):
		return "Fehler: %s" % str(entry["error"])
	return "%s · %s" % [str(entry["name"]), str(entry["id"])]


func _placeholder_image() -> Image:
	var img := Image.create(64, 40, false, Image.FORMAT_RGBA8)
	img.fill(NeonPalette.NIGHT_SKY)
	for i: int in 64:
		img.set_pixel(i, 0, NeonPalette.UI_TEXT_DIM)
		img.set_pixel(i, 39, NeonPalette.UI_TEXT_DIM)
	for i: int in 40:
		img.set_pixel(0, i, NeonPalette.UI_TEXT_DIM)
		img.set_pixel(63, i, NeonPalette.UI_TEXT_DIM)
	return img


func _selected() -> Dictionary:
	var picked := _list.get_selected_items()
	if picked.is_empty() or picked[0] >= _entries.size():
		return {}
	return _entries[picked[0]]


func _dir(entry: Dictionary) -> String:
	var id := str(entry["id"])
	return MapLibrary.user_dir(id) if not id.is_empty() else MapSource.NEONTAL_DIR


func _on_selected(_index: int) -> void:
	var e := _selected()
	if e.is_empty():
		return
	_preview.texture = _icon(e)
	var lines: Array[String] = [str(e["name"])]
	var dir := _dir(e)
	if bool(e["ok"]):
		var map := MapStore.load_map(dir)
		if map != null:
			lines.append("%d × %d m" % [roundi(map.size.x), roundi(map.size.y)])
		if int(e["modified"]) > 0:
			lines.append(Time.get_datetime_string_from_unix_time(int(e["modified"]), true))
		else:
			lines.append("mitgeliefert")
	else:
		lines.append("FEHLER: %s" % str(e["error"]))
	_info.text = "  ·  ".join(lines)
	_set_enabled(&"BtnLaden", bool(e["ok"]))
	_set_enabled(&"BtnAutosave", _autosave_newer(dir))
	var own := str(e["id"]) != ""
	_set_enabled(&"BtnSpeichern", own and session != null and session.map_id == str(e["id"]))
	_set_enabled(&"BtnSaveAs", own and bool(e["ok"]))
	_set_enabled(&"BtnUmbenennen", own)
	_set_enabled(&"BtnLoeschen", own)


func _autosave_newer(dir: String) -> bool:
	if dir.is_empty() or not dir.begins_with(MapLibrary.root + "/"):
		return false
	var main := dir.path_join(MapData.FILE)
	var backup := dir.path_join(MapAutosave.BACKUP_DIR).path_join(MapData.FILE)
	if not FileAccess.file_exists(backup):
		return false
	if not FileAccess.file_exists(main):
		return true  # the map file is lost, its backup is the only copy
	return FileAccess.get_modified_time(backup) > FileAccess.get_modified_time(main)
