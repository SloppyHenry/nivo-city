class_name WaterBar
extends HFlowContainer
## Slim water bar for the context bar: one row with the kinds (Fluss, See, Entfernen; also
## Shift+1–3), steppers for river width and depth and the lake level above the clicked ground,
## buttons to finish the river or take its last point back (reachable with the gamepad), and
## a status line. Wraps when the context bar is narrow (Steam Deck profile).

signal changed(mode: int, width: float, depth: float, rise: float)
signal finish_pressed
signal back_pressed

## Key, label, min, max, step, start value.
const STEPPERS: Array = [
	["breite", "Breite", 4.0, 60.0, 2.0, 14.0],
	["tiefe", "Tiefe", 0.5, 6.0, 0.5, 2.0],
	["pegel", "Pegel", 0.5, 20.0, 0.5, 4.0],
]
const ICONS: Array[StringName] = [&"water", &"terrain", &"trash"]
const HINTS: Array[String] = [
	"Punkte klicken, dann „Fertig“",
	"In eine Mulde klicken",
	"Fluss oder See anklicken",
]

var mode := 0
var _modes: HBoxContainer
var _vals := {}
var _lbls := {}
var _river_btns: Array[Button] = []
var _status: Label


func _ready() -> void:
	add_theme_constant_override("h_separation", 6)
	add_theme_constant_override("v_separation", 3)
	_modes = HBoxContainer.new()
	_modes.add_theme_constant_override("separation", 1)
	add_child(_modes)
	_build_modes()
	for s: Array in STEPPERS:
		_vals[s[0]] = float(s[5])
		_stepper(s)
	for b: Array in [["check", "Fertig", finish_pressed], ["undo", "Punkt zurück", back_pressed]]:
		var sig: Signal = b[2]
		var btn := NeonGlassStyle.nav_btn(b[0], str(b[1]), false, func() -> void: sig.emit(), true)
		btn.custom_minimum_size = Vector2(48.0, 14.0)
		add_child(btn)
		_river_btns.append(btn)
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


func emit_now() -> void:
	set_status(HINTS[mode])
	for b: Button in _river_btns:
		b.visible = mode == BuildWater.Mode.FLUSS
	changed.emit(mode, float(_vals["breite"]), float(_vals["tiefe"]), float(_vals["pegel"]))


func _build_modes() -> void:
	for c: Node in _modes.get_children():
		_modes.remove_child(c)
		c.queue_free()
	for i: int in BuildWater.NAMES.size():
		var tip := "%s (Umschalt+%d)" % [BuildWater.NAMES[i], i + 1]
		var b := NeonGlassStyle.nav_btn(
			ICONS[i], BuildWater.NAMES[i], i == mode, select_mode.bind(i)
		)
		b.tooltip_text = tip
		b.name = "Art%d" % i
		_modes.add_child(b)


func _stepper(s: Array) -> void:
	var key := str(s[0])
	var p := PanelContainer.new()
	p.add_theme_stylebox_override(
		"panel", NeonGlassStyle.glass(Color(NeonPalette.NEON_CYAN, 0.3), 5, 5.0, 1.0, 0.78)
	)
	add_child(p)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 3)
	p.add_child(h)
	NeonGlassStyle.lbl(h, str(s[1]), 6, NeonPalette.UI_TEXT_DIM)
	_lbls[key] = NeonGlassStyle.lbl(h, _fmt(float(s[5])), 6, NeonPalette.UI_TEXT, true, true)
	for d: float in [-float(s[4]), float(s[4])]:
		var b := Button.new()
		b.text = "−" if d < 0.0 else "+"
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(12.0, 13.0)
		b.add_theme_font_size_override("font_size", 6)
		b.add_theme_color_override("font_color", NeonPalette.NEON_CYAN)
		b.add_theme_stylebox_override("normal", NeonGlassStyle.empty_box(1.0, 0.0))
		b.add_theme_stylebox_override(
			"hover", NeonGlassStyle.glass(Color(NeonPalette.NEON_CYAN, 0.5), 3, 1.0, 0.0, 0.5)
		)
		b.pressed.connect(_nudge.bind(key, d, float(s[2]), float(s[3])))
		h.add_child(b)


func _nudge(key: String, delta: float, lo: float, hi: float) -> void:
	_vals[key] = clampf(float(_vals[key]) + delta, lo, hi)
	(_lbls[key] as Label).text = _fmt(float(_vals[key]))
	emit_now()


static func _fmt(v: float) -> String:
	return "%.1f m" % v
