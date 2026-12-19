class_name MapDialogStyle
extends RefCounted
## The Nivo Glass frame of the map dialogs (settings, publishing), like the other editor
## dialogs: glass panel, head with icon, title and key hints, divider.


## Styles [param panel] and returns its content box (`Inhalt`) below the head.
static func frame(panel: PanelContainer, icon: StringName, title: String) -> VBoxContainer:
	panel.theme = UiTheme.build()
	panel.add_theme_stylebox_override(&"panel", NeonMenuStyle.panel(8.0))
	NeonMenuStyle.glass_panel(panel)
	var box := VBoxContainer.new()
	box.name = "Inhalt"
	box.add_theme_constant_override(&"separation", 5)
	panel.add_child(box)
	var head := HBoxContainer.new()
	head.name = "Kopf"
	head.add_theme_constant_override(&"separation", 6)
	box.add_child(head)
	head.add_child(NeonMenuIcon.new(icon, NeonMenuStyle.heading_color, 11.0))
	var label := NeonGlassStyle.lbl(head, title, 9, NeonPalette.MOON, true)
	label.name = "Titel"
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var hints := HintBar.new(6, 7)
	hints.set_hints([["Esc", "Schließen"]], [["B", "Schließen"]])
	head.add_child(hints)
	box.add_child(NeonMenuStyle.divider())
	return box


## Glass button style; [param primary] marks the main action.
static func button(b: Button, primary: bool = false) -> void:
	NeonMenuStyle.style_button(b, primary)
