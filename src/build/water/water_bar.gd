class_name WaterBar
extends HFlowContainer
## Slim water bar for the context bar: a row that wraps on narrow screens (Steam Deck), with
## the kinds as icon buttons (Shift+1–8),
## the name of the chosen kind, the steppers it uses, the dam road toggle, buttons to finish a
## line or take its last point back (reachable with the gamepad) and a status line.

signal changed(mode: int, vals: Dictionary)
signal finish_pressed
signal back_pressed

## Key, label, min, max, step, start value, kinds that show it.
const STEPPERS: Array = [
	["breite", "Breite", 4.0, 60.0, 2.0, 14.0, [0]],
	["tiefe", "Tiefe", 0.5, 6.0, 0.5, 2.0, [0, 4]],
	["pegel", "Pegel", 0.5, 40.0, 0.5, 4.0, [1, 5]],
	["krone", "Krone", 0.5, 6.0, 0.5, 2.0, [2, 3, 4]],
	["stufe", "Stufe", 0.5, 20.0, 0.5, 3.0, [6]],
]
const ICONS: Array[StringName] = [
	&"water", &"layers", &"half_wall", &"wall", &"floor", &"cube", &"sparkle", &"trash"
]
const HINTS: Array[String] = [
	"Punkte klicken, dann „Fertig“",
	"In eine Mulde klicken",
	"Linie am Ufer, Wasserseite zuerst egal",
	"Linie am Ufer: Kai mit Pollern",
	"Ecken klicken, dann „Fertig“",
	"Zwei Punkte quer über das Tal",
	"Auf einen Fluss klicken: Stufe setzen",
	"Gewässer oder Bauwerk anklicken",
]
## Kinds that draw a line of points (finish/back buttons).
const LINE_KINDS: Array[int] = [0, 2, 3, 4]

var mode := 0
var road := false
var _modes: HBoxContainer
var _name: Label
var _vals := {}
var _lbls := {}
var _pills := {}
var _road_btn: Button
var _line_btns: Array[Button] = []
var _status: Label


func _ready() -> void:
	add_theme_constant_override("h_separation", 6)
	add_theme_constant_override("v_separation", 3)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_modes = HBoxContainer.new()
	_modes.add_theme_constant_override("separation", 1)
	add_child(_modes)
	_name = NeonGlassStyle.lbl(self, "", 6, NeonPalette.UI_TEXT, true)
	_name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_build_modes()
	for s: Array in STEPPERS:
		_vals[s[0]] = float(s[5])
		_stepper(s)
	_road_btn = _button(&"road", "Straße", _toggle_road)
	for b: Array in [["check", "Fertig", finish_pressed], ["undo", "Zurück", back_pressed]]:
		var sig: Signal = b[2]
		_line_btns.append(_button(b[0], str(b[1]), func() -> void: sig.emit()))
	_status = NeonGlassStyle.lbl(self, HINTS[0], 6, NeonPalette.UI_TEXT_DIM)
	_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_status.custom_minimum_size.x = 8.0
	visible = false


func select_mode(i: int) -> void:
	mode = clampi(i, 0, BuildWater.NAMES.size() - 1)
	if is_inside_tree():
		_build_modes()
	emit_now()


func set_status(text: String) -> void:
	if _status != null:
		_status.text = text


func values() -> Dictionary:
	var out := _vals.duplicate()
	out["strasse"] = road
	return out


func emit_now() -> void:
	set_status(HINTS[mode])
	_name.text = BuildWater.NAMES[mode]
	for s: Array in STEPPERS:
		(_pills[s[0]] as Control).visible = (s[6] as Array).has(mode)
	_road_btn.visible = mode == BuildWater.Mode.STAUMAUER
	for b: Button in _line_btns:
		b.visible = LINE_KINDS.has(mode)
	_link_focus.call_deferred()
	changed.emit(mode, values())


## Left/right on the pad walk all visible buttons in order, also across a wrapped row.
func _link_focus() -> void:
	var list: Array[Control] = []
	for c: Node in find_children("*", "BaseButton", true, false):
		var b := c as Control
		if b.is_visible_in_tree() and b.focus_mode != Control.FOCUS_NONE:
			list.append(b)
	for i: int in list.size():
		var b := list[i]
		b.focus_neighbor_right = b.get_path_to(list[(i + 1) % list.size()])
		b.focus_neighbor_left = b.get_path_to(list[i - 1])


func _toggle_road() -> void:
	road = not road
	NeonMenuStyle.set_lit(_road_btn, road)
	emit_now()


func _build_modes() -> void:
	for c: Node in _modes.get_children():
		_modes.remove_child(c)
		c.queue_free()
	for i: int in BuildWater.NAMES.size():
		var tip := "%s (Umschalt+%d)\n%s" % [BuildWater.NAMES[i], i + 1, HINTS[i]]
		var b := NeonGlassStyle.icon_tool_btn(
			ICONS[i],
			tip,
			i == mode,
			NeonMenuStyle.heading_color,
			select_mode.bind(i),
			Vector2(14, 14)
		)
		b.name = "Art%d" % i
		_modes.add_child(b)


func _button(icon: StringName, text: String, cb: Callable) -> Button:
	var b := NeonGlassStyle.nav_btn(icon, text, false, cb, true)
	b.name = text  # the label sits in a child: the pad and tests find the button by name
	b.tooltip_text = text
	b.custom_minimum_size = Vector2(48.0, 14.0)
	add_child(b)
	return b


func _stepper(s: Array) -> void:
	var key := str(s[0])
	var p := PanelContainer.new()
	p.add_theme_stylebox_override(
		"panel", NeonGlassStyle.glass(Color(NeonMenuColors.violet, 0.45), 5, 5.0, 1.0, 0.78)
	)
	add_child(p)
	_pills[key] = p
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 3)
	p.add_child(h)
	NeonGlassStyle.lbl(h, str(s[1]), 6, NeonPalette.UI_TEXT_DIM)
	_lbls[key] = NeonGlassStyle.lbl(h, _fmt(float(s[5])), 6, NeonPalette.UI_TEXT, true)
	for d: float in [-float(s[4]), float(s[4])]:
		var b := Button.new()
		b.text = "−" if d < 0.0 else "+"
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(12.0, 13.0)
		b.add_theme_font_size_override("font_size", 6)
		b.add_theme_color_override("font_color", NeonMenuStyle.heading_color)
		b.add_theme_stylebox_override("normal", NeonGlassStyle.empty_box(1.0, 0.0))
		b.add_theme_stylebox_override(
			"hover", NeonGlassStyle.glass(Color(NeonMenuStyle.rim, 0.8), 3, 1.0, 0.0, 0.5)
		)
		b.pressed.connect(_nudge.bind(key, d, float(s[2]), float(s[3])))
		h.add_child(b)


func _nudge(key: String, delta: float, lo: float, hi: float) -> void:
	_vals[key] = clampf(float(_vals[key]) + delta, lo, hi)
	(_lbls[key] as Label).text = _fmt(float(_vals[key]))
	emit_now()


static func _fmt(v: float) -> String:
	return "%.1f m" % v
