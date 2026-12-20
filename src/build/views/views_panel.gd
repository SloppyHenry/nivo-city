class_name ViewsPanel
extends RefCounted
## Screen part of the editor views: the "Ansicht ▾" menu in the top bar (one view at a
## time plus "Aus") and the small legend at the right edge, with progress and "Abbrechen"
## for the traffic trial run.

signal chosen(view: int)
signal cancel_pressed

var menu: MenuButton
var legend: PanelContainer
var _rows: VBoxContainer
var _title: Label
var _progress: ProgressBar
var _cancel: Button
var _note: Label


## Puts the menu after the "Karte" menu of [param dock] and the legend at its right edge.
func build(dock: BuildDock) -> void:
	menu = MenuButton.new()
	menu.name = "AnsichtMenue"
	menu.text = "Ansicht ▾"
	menu.tooltip_text = "Ansichten über der Karte (V: weiter, Umschalt+V: zurück)"
	menu.focus_mode = Control.FOCUS_NONE
	menu.custom_minimum_size.y = 13.0
	NeonMenuStyle.style_button(menu)
	menu.add_theme_font_size_override("font_size", NeonMenuStyle.SIZE_ROW)
	var pop := menu.get_popup()
	pop.add_theme_font_size_override("font_size", NeonMenuStyle.SIZE_ROW)
	for i: int in ViewCatalog.NAMES.size():
		pop.add_radio_check_item(ViewCatalog.NAMES[i], i)
	pop.id_pressed.connect(func(i: int) -> void: chosen.emit(i))
	var row := dock.top_row()
	row.add_child(menu)
	row.move_child(menu, dock.map_menu_index() + 1)
	dock.views_menu = menu
	_legend(dock)


func _legend(dock: BuildDock) -> void:
	legend = BuildDockLayout.panel(dock)
	legend.name = "Legende"
	legend.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	legend.offset_right = -BuildDockLayout.MARGIN
	legend.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	legend.grow_vertical = Control.GROW_DIRECTION_BOTH
	legend.mouse_filter = Control.MOUSE_FILTER_PASS
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 1)
	legend.add_child(box)
	_title = BuildDockLayout.label(box, "", NeonMenuStyle.SIZE_ROW, NeonPalette.UI_TEXT, true)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 1)
	box.add_child(_rows)
	_note = BuildDockLayout.label(box, "", NeonMenuStyle.SIZE_SMALL, NeonPalette.UI_TEXT_DIM)
	_progress = ProgressBar.new()
	_progress.custom_minimum_size = Vector2(70.0, 6.0)
	_progress.max_value = 1.0
	NeonMenuStyle.style_progress_bar(_progress, 6.0)
	box.add_child(_progress)
	_cancel = BuildDockLayout.chip("Abbrechen (Esc)", false, cancel_pressed.emit)
	box.add_child(_cancel)
	legend.visible = false


## Shows [param view] in the menu and its legend (hidden for "Aus").
func show_view(view: int) -> void:
	var pop := menu.get_popup()
	for i: int in pop.item_count:
		pop.set_item_checked(i, pop.get_item_id(i) == view)
	menu.text = "Ansicht ▾" if view == 0 else "Ansicht: %s ▾" % ViewCatalog.NAMES[view]
	legend.visible = view != 0
	_title.text = ViewCatalog.NAMES[view]
	for c: Node in _rows.get_children():
		c.queue_free()
	for r: Array in ViewCatalog.legend(view):
		_row(r[0], r[1])
	set_progress(-1.0, "")


func _row(color: Color, text: String) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 3)
	var sw := ColorRect.new()
	sw.color = color
	sw.custom_minimum_size = Vector2(8.0, 5.0)
	sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(sw)
	BuildDockLayout.label(h, text, NeonMenuStyle.SIZE_SMALL, NeonPalette.UI_TEXT)
	_rows.add_child(h)


## Progress of a running computation (0…1, negative hides it) and a short note.
func set_progress(share: float, note: String) -> void:
	_progress.visible = share >= 0.0
	_cancel.visible = share >= 0.0
	_progress.value = maxf(share, 0.0)
	_note.text = note
	_note.visible = not note.is_empty()


## Opens the menu with the current view focused (gamepad, "Karte" menu).
func open(view: int) -> void:
	menu.show_popup()
	menu.get_popup().set_focused_item(view)
