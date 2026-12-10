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
	theme = NeonThemeBuilder.build()
	name = "StartDialog"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(300.0, 0.0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = NeonPalette.NIGHT_SKY
	sb.border_color = NeonPalette.UI_ACCENT
	sb.set_border_width_all(1)
	sb.set_content_margin_all(12.0)
	add_theme_stylebox_override(&"panel", sb)
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 8)
	add_child(box)
	var title := Label.new()
	title.text = "STADT-EDITOR"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	_current = Label.new()
	_current.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_current.add_theme_font_size_override(&"font_size", 8)
	box.add_child(_current)
	_first = _button(box, "BtnOeffnen", "Bestehende Karte öffnen", open_pressed)
	_button(box, "BtnNeu", "Neue Karte anlegen", new_pressed)
	_button(box, "BtnWeiter", "Aktuelle Karte weiterbearbeiten", continue_pressed)


## Shows the dialog centered; [current_name] is the map that is loaded now.
func open(current_name: String) -> void:
	_current.text = "Geladen: %s" % current_name
	visible = true
	set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_first.grab_focus.call_deferred()


func _button(parent: Node, node_name: String, text: String, sig: Signal) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.custom_minimum_size = Vector2(0.0, 28.0)
	b.pressed.connect(
		func() -> void:
			visible = false
			sig.emit()
	)
	parent.add_child(b)
	return b
