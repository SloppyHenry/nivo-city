class_name TerrainBar
extends VBoxContainer
## Neon-glass terrain dock bar: the brush modes as wrapping icon buttons ([TerrainModeRow]),
## the soil dropdown (only for "Boden"), sliders for size and strength, and a toggle for the
## folded generator row (seed, hills, mountains, valleys, generate).

signal brush_changed(mode: int, radius: float, strength: float, soil: int)
signal generate_pressed(params: Dictionary)
signal save_pressed

const MODES: Array[String] = TerrainBrush.NAMES

var _mode := TerrainModeRow.new()
var _soil: OptionButton
var _gen_row: HFlowContainer
var _vals: Dictionary = {
	"radius": 40.0, "staerke": 1.0, "seed": 1.0, "huegel": 0.5, "berge": 0.3, "taeler": 0.4
}
var _val_lbls: Dictionary = {}
var _progress: ProgressBar
var _warn: Label
var _status: Label


func _ready() -> void:
	add_theme_constant_override("separation", 3)
	add_child(_mode)
	_mode.mode_picked.connect(func(_i: int) -> void: _emit())
	var row1 := _row()
	_soil = _make_dropdown(row1, HeightField.SOIL_NAMES, 46.0)
	_soil.visible = false
	_add_slider_pill(row1, "radius", "Größe", 4.0, 200.0, 4.0, true)
	var row2 := _row()
	_add_slider_pill(row2, "staerke", "Stärke", 0.1, 4.0, 0.1, false)
	var more := NeonGlassStyle.icon_tool_btn(
		&"sparkle", "Gelände erzeugen …", false, NeonPalette.NEON_CYAN, _toggle_gen, Vector2(16, 15)
	)
	row2.add_child(more)
	_progress = ProgressBar.new()
	_progress.custom_minimum_size = Vector2(30.0, 8.0)
	_progress.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_progress.show_percentage = false
	_progress.visible = false
	row2.add_child(_progress)
	_warn = NeonGlassStyle.lbl(row2, "", 5, NeonPalette.SIGNAL_YELLOW)
	_status = NeonGlassStyle.lbl(row2, "", 5, NeonPalette.UI_TEXT_DIM)
	_gen_row = HFlowContainer.new()
	_gen_row.add_theme_constant_override("h_separation", 4)
	_gen_row.add_theme_constant_override("v_separation", 3)
	_gen_row.visible = false
	add_child(_gen_row)
	_add_stepper_pill(_gen_row, "seed", "Seed", 1.0, 99999.0, 1.0, true)
	_add_stepper_pill(_gen_row, "huegel", "Hügel", 0.0, 1.5, 0.1, false)
	_add_stepper_pill(_gen_row, "berge", "Berge", 0.0, 1.5, 0.1, false)
	_add_stepper_pill(_gen_row, "taeler", "Täler", 0.0, 1.5, 0.1, false)
	var gen := NeonGlassStyle.nav_btn(
		&"sparkle", "Erzeugen", false, func() -> void: generate_pressed.emit(params()), true
	)
	gen.custom_minimum_size = Vector2(56.0, 15.0)
	_gen_row.add_child(gen)
	visible = false


func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	add_child(row)
	return row


func params() -> Dictionary:
	return {
		"seed": int(_vals["seed"]),
		"huegel": float(_vals["huegel"]),
		"berge": float(_vals["berge"]),
		"taeler": float(_vals["taeler"]),
	}


func select_mode(i: int) -> void:
	_mode.select(i)
	_emit()


func _toggle_gen() -> void:
	_gen_row.visible = not _gen_row.visible


func set_progress(v: float) -> void:
	_progress.visible = v > 0.0 and v < 1.0
	_progress.value = v * 100.0


func set_warning(lines: Array[String]) -> void:
	_warn.text = "" if lines.is_empty() else "⚠ %d" % lines.size()
	_warn.tooltip_text = "\n".join(lines.slice(0, 12))
	_warn.mouse_filter = Control.MOUSE_FILTER_PASS


func set_status(text: String) -> void:
	_status.text = text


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
	NeonGlassStyle.lbl(h, title, 5, NeonPalette.UI_TEXT_DIM)
	var vl := NeonGlassStyle.lbl(
		h, _fmt(float(_vals[key]), is_int), 5, NeonPalette.UI_TEXT, true, true
	)
	vl.custom_minimum_size.x = 18.0
	_val_lbls[key] = vl
	var sl := HSlider.new()
	sl.min_value = lo
	sl.max_value = hi
	sl.step = step
	sl.value = float(_vals[key])
	sl.focus_mode = Control.FOCUS_NONE
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.custom_minimum_size = Vector2(54.0, 10.0)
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
			vl.text = _fmt(v, is_int)
			_emit()
	)
	h.add_child(sl)


func _add_stepper_pill(
	parent: Node, key: String, title: String, lo: float, hi: float, step: float, is_int: bool
) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override(
		"panel", NeonGlassStyle.glass(Color(NeonPalette.NEON_VIOLET, 0.35), 5, 5.0, 1.0, 0.78)
	)
	parent.add_child(p)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 3)
	p.add_child(h)
	NeonGlassStyle.lbl(h, title, 5, NeonPalette.UI_TEXT_DIM)
	var vl := NeonGlassStyle.lbl(
		h, _fmt(float(_vals[key]), is_int), 5, NeonPalette.UI_TEXT, true, true
	)
	_val_lbls[key] = vl
	var dn := _tiny_btn("-", func() -> void: _nudge(key, -step, lo, hi, is_int))
	var up := _tiny_btn("+", func() -> void: _nudge(key, step, lo, hi, is_int))
	h.add_child(dn)
	h.add_child(up)


func _nudge(key: String, delta: float, lo: float, hi: float, is_int: bool) -> void:
	var nv := clampf(float(_vals[key]) + delta, lo, hi)
	_vals[key] = roundf(nv) if is_int else snappedf(nv, 0.1)
	(_val_lbls[key] as Label).text = _fmt(float(_vals[key]), is_int)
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
