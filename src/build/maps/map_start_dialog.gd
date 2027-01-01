class_name MapStartDialog
extends PanelContainer
## Start screen of the editor: open an existing map, create a new one or keep
## editing the map that is loaded. Shown once when coming from the main menu, and after an
## unclean close with the autosave as its own entry.

signal open_pressed
signal new_pressed
signal continue_pressed
signal restore_pressed(dir: String)

var _current: Label
var _first: Button
var _restore: Button
var _note: Label
var _recover_dir := ""


func _ready() -> void:
	theme = UiTheme.build()
	name = "StartDialog"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(236.0, 0.0)
	add_theme_stylebox_override(&"panel", NeonMenuStyle.panel(10.0))
	NeonMenuStyle.glass_panel(self)
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 5)
	add_child(box)
	var hdr := HBoxContainer.new()
	hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	hdr.add_theme_constant_override(&"separation", 6)
	box.add_child(hdr)
	hdr.add_child(UiIcon.new(&"skyline", NeonMenuStyle.heading_color, 13.0))
	var title := Label.new()
	title.text = "Stadt-Editor"
	title.add_theme_font_size_override(&"font_size", NeonMenuStyle.SIZE_TITLE)
	title.add_theme_color_override(&"font_color", NeonPalette.MOON)
	if UiFonts.sans_medium() != null:
		title.add_theme_font_override(&"font", UiFonts.sans_medium())
	hdr.add_child(title)
	_current = Label.new()
	_current.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_current.add_theme_font_size_override(&"font_size", NeonMenuStyle.SIZE_SMALL)
	_current.add_theme_color_override(&"font_color", NeonPalette.UI_TEXT_DIM)
	box.add_child(_current)
	_note = Label.new()
	_note.name = "Hinweis"
	_note.text = "Der Editor wurde nicht sauber beendet."
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.add_theme_font_size_override(&"font_size", NeonMenuStyle.SIZE_SMALL)
	_note.add_theme_color_override(&"font_color", NeonPalette.MOON)
	_note.visible = false
	box.add_child(_note)
	box.add_child(NeonMenuStyle.divider())
	_restore = _button(box, "BtnWiederherstellen", "Letzten Stand wiederherstellen", null, true)
	_restore.pressed.connect(func() -> void: restore_pressed.emit(_recover_dir))
	_restore.visible = false
	_first = _button(box, "BtnOeffnen", "Bestehende Karte öffnen", open_pressed, false)
	_button(box, "BtnNeu", "Neue Karte anlegen", new_pressed, false)
	_button(box, "BtnWeiter", "Aktuelle Karte weiterbearbeiten", continue_pressed, true)
	box.add_child(NeonMenuStyle.divider())
	var hints := HintBar.new(6, 7)
	hints.alignment = BoxContainer.ALIGNMENT_CENTER
	hints.set_hints([["↑/↓", "Wählen"], ["Enter", "Öffnen"]], [["↑/↓", "Wählen"], ["A", "Öffnen"]])
	box.add_child(hints)


## Shows the dialog centered; [current_name] is the map that is loaded now.
func open(current_name: String) -> void:
	_current.text = "Geladen: %s" % current_name
	visible = true
	set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	(_restore if _restore.visible else _first).grab_focus.call_deferred()


## Adds the entry that loads the autosave in [param dir] (after an unclean close).
func offer_recovery(dir: String) -> void:
	_recover_dir = dir
	# One highlighted choice only.
	var weiter := find_child("BtnWeiter", true, false) as Button
	NeonMenuStyle.style_button(weiter, false)
	weiter.add_theme_font_size_override(&"font_size", NeonMenuStyle.SIZE_ROW)
	_restore.visible = true
	_note.visible = true


func _button(parent: Node, node_name: String, text: String, sig: Variant, primary: bool) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.custom_minimum_size = Vector2(0.0, 20.0)
	NeonMenuStyle.style_button(b, primary)
	b.add_theme_font_size_override(&"font_size", NeonMenuStyle.SIZE_ROW)
	b.pressed.connect(
		func() -> void:
			visible = false
			if sig is Signal:
				(sig as Signal).emit()
	)
	parent.add_child(b)
	return b
