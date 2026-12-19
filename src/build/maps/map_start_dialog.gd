class_name MapStartDialog
extends PanelContainer
## Start screen of the editor: open an existing map, create a new one or keep
## editing the map that is loaded. Shown once when coming from the main menu.

signal open_pressed
signal new_pressed
signal continue_pressed

var _current: Label
var _first: Button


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
	hdr.add_child(NeonMenuIcon.new(&"skyline", NeonMenuStyle.heading_color, 13.0))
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
	box.add_child(NeonMenuStyle.divider())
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
	_first.grab_focus.call_deferred()


func _button(parent: Node, node_name: String, text: String, sig: Signal, primary: bool) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.custom_minimum_size = Vector2(0.0, 20.0)
	NeonMenuStyle.style_button(b, primary)
	b.add_theme_font_size_override(&"font_size", NeonMenuStyle.SIZE_ROW)
	b.pressed.connect(
		func() -> void:
			visible = false
			sig.emit()
	)
	parent.add_child(b)
	return b
