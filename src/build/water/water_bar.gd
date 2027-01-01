class_name WaterBar
extends HFlowContainer
## Slim water bar for the context bar: a row that wraps on narrow screens (Steam Deck), with
## the kinds as icon buttons (Shift+1–8),
## the name of the chosen kind, the steppers it uses, toggles (dam road, slabs), buttons to
## finish a line or take its last point back (reachable with the gamepad) and a status line.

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
	&"water", &"layers", &"half_wall", &"wall", &"floor", &"cube", &"sparkle", &"pin"
]
const HINTS: Array[String] = [
	"Punkte klicken, dann „Fertig“",
	"In eine Mulde klicken",
	"Linie am Ufer, Wasserseite zuerst egal",
	"Linie am Ufer: Kai mit Pollern",
	"Ecken am Ufer oder auf ebenem Stadtboden klicken, dann „Fertig“",
	"Zwei Punkte quer über das Tal",
	"Auf einen Fluss klicken: Stufe setzen",
	"An die Kante einer Kaimauer klicken",
]
## Kinds that draw a line of points (finish/back buttons).
const LINE_KINDS: Array[int] = [0, 2, 3, 4]

var mode := 0
var road := false
## Sidewalk slabs on the quays of a basin in the city.
var slabs := true
var _modes: HBoxContainer
var _name: Label
var _vals := {}
var _pills := {}
var _road_btn: Button
var _slab_btn: Button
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
	_road_btn = _button(&"road", "Straße", _toggle_road, "Straße über die Staumauer")
	_slab_btn = _button(&"floor", "Pflaster", _toggle_slabs, "Kai in der Stadt mit Gehwegplatten")
	NeonMenuStyle.set_lit(_slab_btn, slabs)
	_line_btns = [
		_button(&"check", "Fertig", finish_pressed.emit, "Linie bauen (Rechtsklick, Enter)"),
		_button(&"undo", "Zurück", back_pressed.emit, "Letzten Punkt zurück (Rücktaste)"),
	]
	_status = NeonGlassStyle.lbl(self, "", 6, NeonPalette.UI_TEXT_DIM)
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
	out["pflaster"] = slabs
	return out


func emit_now() -> void:
	set_status("")
	_name.text = BuildWater.NAMES[mode]
	for s: Array in STEPPERS:
		(_pills[s[0]] as Control).visible = (s[6] as Array).has(mode)
	_road_btn.visible = mode == BuildWater.Mode.STAUMAUER
	_slab_btn.visible = mode == BuildWater.Mode.BECKEN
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


func _toggle_slabs() -> void:
	slabs = not slabs
	NeonMenuStyle.set_lit(_slab_btn, slabs)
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


func _button(icon: StringName, text: String, cb: Callable, tip: String) -> Button:
	var b := ToolModes.action(icon, text, tip, cb)
	add_child(b)
	return b


func _stepper(s: Array) -> void:
	var key := str(s[0])
	var pill := ToolStepper.new(str(s[1]), float(s[2]), float(s[3]), float(s[4]), float(s[5]), " m")
	pill.slider.visible = false  # two values side by side: only − and +
	pill.changed.connect(
		func(v: float) -> void:
			_vals[key] = v
			emit_now()
	)
	add_child(pill)
	_pills[key] = pill


## Shift+digit: kind [param i]; false if there is none.
func pick(i: int) -> bool:
	if i < BuildWater.NAMES.size():
		select_mode(i)
	return i < BuildWater.NAMES.size()


## Keys +/−: the first value the chosen kind uses, one step up or down; false without one.
func nudge(direction: int) -> bool:
	for s: Array in STEPPERS:
		if (s[6] as Array).has(mode):
			(_pills[s[0]] as ToolStepper).nudge(direction)
			return true
	return false
