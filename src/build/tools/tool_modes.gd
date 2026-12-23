class_name ToolModes
extends HFlowContainer
## Mode row at the start of a tool's bar: one chip per mode, the chosen one lit. Every tool
## reaches its modes with Shift+digit in this order ([ToolKeys]).

signal picked(mode: int)

var mode := 0
var _chips: Array[Button] = []


## [param tips]: one description per mode for the tooltip (may be shorter than the names).
func _init(names: Array[String], tips: Array[String] = []) -> void:
	add_theme_constant_override("h_separation", 2)
	add_theme_constant_override("v_separation", 2)
	for i: int in names.size():
		var b := BuildDockLayout.chip(names[i], false, pick.bind(i))
		b.name = "Modus%d" % i
		b.tooltip_text = "%s (Umschalt+%d)" % [names[i], i + 1]
		if i < tips.size():
			b.tooltip_text += "\n" + tips[i]
		add_child(b)
		_chips.append(b)
	select(0)


## Chooses mode [param i] and reports it.
func pick(i: int) -> void:
	select(i)
	picked.emit(mode)


## Chooses mode [param i] without a signal.
func select(i: int) -> void:
	mode = clampi(i, 0, _chips.size() - 1)
	for k: int in _chips.size():
		NeonMenuStyle.set_lit(_chips[k], k == mode)


func count() -> int:
	return _chips.size()


## Action button of a tool bar ("Fertig", "Zurück", "Drehen"), the same in every bar.
static func action(icon: StringName, text: String, tip: String, cb: Callable) -> Button:
	var b := NeonGlassStyle.nav_btn(icon, text, false, cb, true)
	for part: Node in b.get_child(b.get_child_count() - 1).get_children():
		if part is NeonVectorIcon:
			(part as NeonVectorIcon).tint = NeonMenuStyle.heading_color
		elif part is Label:  # dim text would read as "switched off"
			(part as Label).add_theme_color_override("font_color", NeonPalette.UI_TEXT)
	b.name = text  # the label sits in a child: the pad and tests find the button by name
	b.tooltip_text = tip
	b.custom_minimum_size.y = 14.0
	return b
