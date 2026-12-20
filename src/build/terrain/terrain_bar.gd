class_name TerrainBar
extends VBoxContainer
## Slim terrain bar for the context bar: one row with the brush name and modes as icon
## buttons ([TerrainModeRow]), the soil dropdown (only for "Boden"), size and strength (slider
## for the mouse, − and + for the gamepad) and "Generator", which opens the dialog
## "Landschaft erzeugen" ([LandscapeDialog]). Every control is a button the gamepad can
## reach ([BuildDockPad]); the focused brush's description shows in the status.

signal brush_changed(mode: int, radius: float, strength: float, soil: int)
## Settings for the generator (the dialog, window runs); see [LandscapeParams].
signal generate_pressed(params: Dictionary)
signal generator_pressed
signal save_pressed

const MODES: Array[String] = TerrainBrush.NAMES

var _mode := TerrainModeRow.new()
var _soil: OptionButton
var _vals: Dictionary = {"radius": 40.0, "staerke": 1.0}
var _val_lbls: Dictionary = {}
var _sliders: Dictionary = {}
var _status_text := ""
var _progress: ProgressBar
var _warn: Label
var _status: Label


func _ready() -> void:
	add_theme_constant_override("separation", 3)
	var row := _flow()
	row.add_child(_mode)
	_mode.mode_picked.connect(func(_i: int) -> void: _emit())
	_mode.hint_changed.connect(_show_hint)
	_soil = _make_dropdown(row, HeightField.SOIL_NAMES, 46.0)
	_soil.visible = false
	_add_slider_pill(row, "radius", "Größe", 4.0, 200.0, 4.0, true)
	_add_slider_pill(row, "staerke", "Stärke", 0.1, 4.0, 0.1, false)
	var more := NeonGlassStyle.nav_btn(&"sparkle", "Generator", false, _open_gen, true)
	more.tooltip_text = "Landschaft erzeugen: Vorlage, Berge, Flüsse, Stadt"
	more.name = "Generator"
	row.add_child(more)
	_progress = ProgressBar.new()
	_progress.custom_minimum_size = Vector2(36.0, 6.0)
	_progress.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	NeonMenuStyle.style_progress_bar(_progress, 6.0)
	_progress.visible = false
	row.add_child(_progress)
	_warn = NeonGlassStyle.lbl(row, "", 6, NeonPalette.SIGNAL_YELLOW)
	_warn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_warn.visible = false
	_status = NeonGlassStyle.lbl(row, "", 6, NeonPalette.UI_TEXT_DIM)
	_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_status.clip_text = true
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_status.visible = false
	visible = false


## A row that the context bar wraps at its width (Steam Deck: bigger frame, less room).
func _flow() -> HFlowContainer:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 4)
	row.add_theme_constant_override("v_separation", 3)
	add_child(row)
	return row


func select_mode(i: int) -> void:
	_mode.select(i)
	_emit()


func _open_gen() -> void:
	generator_pressed.emit()


func set_progress(v: float) -> void:
	_progress.visible = v > 0.0 and v < 1.0
	_progress.value = v * 100.0


func set_warning(lines: Array[String]) -> void:
	_warn.text = "" if lines.is_empty() else "⚠ %d" % lines.size()
	_warn.visible = not lines.is_empty()
	_warn.tooltip_text = "\n".join(lines.slice(0, 12))
	_warn.mouse_filter = Control.MOUSE_FILTER_PASS
	_refit_context()


func set_status(text: String) -> void:
	_status_text = text
	_status.text = text
	_status.visible = not text.is_empty()
	_refit_context()


## Description of the focused brush in the status (empty: back to the normal status).
func _show_hint(text: String) -> void:
	var shown := text if not text.is_empty() else _status_text
	_status.text = shown
	_status.visible = not shown.is_empty()
	_refit_context()


func _refit_context() -> void:
	var p := get_parent()
	while p != null:
		if p is BuildContextBar:
			(p as BuildContextBar).refit.call_deferred()
			return
		p = p.get_parent()


## Name of the brush the bar shows (chosen, focused or under the mouse).
func shown_name() -> String:
	return _mode.shown_name()


func emit_now() -> void:
	_emit()


func _emit() -> void:
	_soil.visible = _mode.mode == TerrainBrush.Mode.BODEN
	brush_changed.emit(_mode.mode, float(_vals["radius"]), float(_vals["staerke"]), _soil.selected)


func _make_dropdown(parent: Node, items: Array, width: float) -> OptionButton:
	var ob := OptionButton.new()
	ob.focus_mode = Control.FOCUS_NONE
	ob.custom_minimum_size = Vector2(width, 16.0)
	ob.add_theme_font_size_override("font_size", 5)
	ob.add_theme_color_override("font_color", NeonPalette.UI_TEXT)
	var sb := NeonGlassStyle.glass(Color(NeonPalette.NEON_VIOLET, 0.45), 5, 5.0, 2.0, 0.85)
	ob.add_theme_stylebox_override("normal", sb)
	ob.add_theme_stylebox_override(
		"hover", NeonGlassStyle.glass(Color(NeonPalette.NEON_CYAN, 0.6), 5, 5.0, 2.0, 0.9)
	)
	ob.add_theme_stylebox_override("pressed", sb)
	for it: Variant in items:
		ob.add_item(str(it))
	ob.item_selected.connect(func(_i: int) -> void: _emit())
	parent.add_child(ob)
	return ob


func _add_slider_pill(
	parent: Node, key: String, title: String, lo: float, hi: float, step: float, is_int: bool
) -> void:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override(
		"panel", NeonGlassStyle.glass(Color(NeonPalette.NEON_VIOLET, 0.35), 5, 5.0, 2.0, 0.78)
	)
	parent.add_child(p)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	p.add_child(h)
	NeonGlassStyle.lbl(h, title, 6, NeonPalette.UI_TEXT_DIM)
	var vl := NeonGlassStyle.lbl(
		h, _fmt(float(_vals[key]), is_int), 6, NeonPalette.UI_TEXT, true, true
	)
	vl.custom_minimum_size.x = 18.0
	_val_lbls[key] = vl
	h.add_child(_tiny_btn("−", func() -> void: _nudge(key, -step, lo, hi, is_int)))
	h.add_child(_slider(key, lo, hi, step, is_int))
	h.add_child(_tiny_btn("+", func() -> void: _nudge(key, step, lo, hi, is_int)))


func _slider(key: String, lo: float, hi: float, step: float, is_int: bool) -> HSlider:
	var sl := HSlider.new()
	sl.min_value = lo
	sl.max_value = hi
	sl.step = step
	sl.value = float(_vals[key])
	sl.focus_mode = Control.FOCUS_NONE
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.custom_minimum_size = Vector2(40.0, 10.0)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(NeonPalette.SIDEWALK_JOINT, 0.45)
	track.set_corner_radius_all(2)
	track.content_margin_top = 1.5
	track.content_margin_bottom = 1.5
	var fill := StyleBoxFlat.new()
	fill.bg_color = NeonPalette.NEON_CYAN
	fill.set_corner_radius_all(2)
	sl.add_theme_stylebox_override("slider", track)
	sl.add_theme_stylebox_override("grabber_area", fill)
	sl.add_theme_stylebox_override("grabber_area_highlight", fill)
	sl.value_changed.connect(
		func(v: float) -> void:
			_vals[key] = v
			(_val_lbls[key] as Label).text = _fmt(v, is_int)
			_emit()
	)
	_sliders[key] = sl
	return sl


func _nudge(key: String, delta: float, lo: float, hi: float, is_int: bool) -> void:
	var nv := clampf(float(_vals[key]) + delta, lo, hi)
	_vals[key] = roundf(nv) if is_int else snappedf(nv, 0.1)
	(_val_lbls[key] as Label).text = _fmt(float(_vals[key]), is_int)
	if _sliders.has(key):
		(_sliders[key] as HSlider).set_value_no_signal(float(_vals[key]))
	_emit()


func _tiny_btn(txt: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(11.0, 12.0)
	b.add_theme_font_size_override("font_size", 5)
	b.add_theme_color_override("font_color", NeonPalette.NEON_CYAN)
	b.add_theme_stylebox_override("normal", NeonGlassStyle.empty_box(1.0, 0.0))
	b.add_theme_stylebox_override(
		"hover", NeonGlassStyle.glass(Color(NeonPalette.NEON_CYAN, 0.5), 3, 1.0, 0.0, 0.5)
	)
	b.pressed.connect(cb)
	return b


static func _fmt(v: float, is_int: bool) -> String:
	return str(roundi(v)) if is_int else "%.1f" % v
