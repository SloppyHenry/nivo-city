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
	custom_minimum_size = Vector2(215.0, 0.0)
	add_theme_stylebox_override(
		&"panel", NeonHudStyle.panel(NeonPalette.NIGHT_SKY, NeonPalette.NEON_VIOLET, 0.0)
	)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override(&"separation", 0)
	add_child(outer)
	outer.add_child(NeonHudStyle.dual_top_bar(NeonPalette.NEON_PINK, NeonPalette.NEON_CYAN))
	var m := MarginContainer.new()
	m.add_theme_constant_override(&"margin_left", 10)
	m.add_theme_constant_override(&"margin_right", 10)
	m.add_theme_constant_override(&"margin_top", 8)
	m.add_theme_constant_override(&"margin_bottom", 8)
	outer.add_child(m)
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 5)
	m.add_child(box)
	var hdr := HBoxContainer.new()
	hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	hdr.add_theme_constant_override(&"separation", 5)
	box.add_child(hdr)
	hdr.add_child(PixelIcon.new(&"skyline", NeonPalette.NEON_PINK, 9.0))
	var title := Label.new()
	title.text = "STADT-EDITOR"
	title.add_theme_font_size_override(&"font_size", 7)
	title.add_theme_color_override(&"font_color", NeonPalette.NEON_CYAN)
	hdr.add_child(title)
	_current = Label.new()
	_current.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_current.add_theme_font_size_override(&"font_size", 5)
	_current.add_theme_color_override(&"font_color", NeonPalette.UI_TEXT_DIM)
	box.add_child(_current)
	box.add_child(NeonHudStyle.hline(NeonPalette.NEON_VIOLET))
	_first = _button(box, "BtnOeffnen", "Bestehende Karte öffnen", open_pressed, false)
	_button(box, "BtnNeu", "Neue Karte anlegen", new_pressed, false)
	_button(box, "BtnWeiter", "Aktuelle Karte weiterbearbeiten", continue_pressed, true)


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
	b.add_theme_font_size_override(&"font_size", 6)
	var fill := NeonHudStyle.cta_magenta() if primary else NeonPalette.ASPHALT
	var border := NeonPalette.NEON_PINK if primary else NeonPalette.SIDEWALK_JOINT
	b.add_theme_stylebox_override(&"normal", NeonHudStyle.panel(fill, border, 3.0))
	b.add_theme_stylebox_override(
		&"hover", NeonHudStyle.panel(NeonPalette.SIDEWALK, NeonPalette.NEON_CYAN, 3.0)
	)
	b.add_theme_stylebox_override(
		&"focus", NeonHudStyle.panel(NeonPalette.SIDEWALK, NeonPalette.NEON_CYAN, 3.0)
	)
	b.pressed.connect(
		func() -> void:
			visible = false
			sig.emit()
	)
	parent.add_child(b)
	return b
