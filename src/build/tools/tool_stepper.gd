class_name ToolStepper
extends PanelContainer
## One value of an editor tool in the context bar: "Radius 12 m − ▬▬ +". The same widget for
## every tool: slider for the mouse, − and + for the gamepad ([PadControls] also
## changes it with ↑/↓), and the keys +/− go through [method nudge].

signal changed(value: float)

var value := 0.0
var slider: HSlider
## Set: − and + call it with the direction instead of counting here ([method stepping]).
var _on_step: Callable

var _lo := 0.0
var _hi := 1.0
var _step := 1.0
var _suffix := ""
var _shown: Label


func _init(title: String, lo: float, hi: float, step: float, start: float, suffix := "") -> void:
	_lo = lo
	_hi = hi
	_step = step
	_suffix = suffix
	value = start
	add_theme_stylebox_override(
		"panel",
		NeonGlassStyle.glass(
			Color(NeonPalette.NEON_VIOLET, 0.35), NeonMenuStyle.RADIUS, 5.0, 1.0, 0.78
		)
	)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	add_child(row)
	NeonGlassStyle.lbl(row, title, 6, NeonPalette.UI_TEXT_DIM)
	_shown = NeonGlassStyle.lbl(row, "", 6, NeonPalette.UI_TEXT, true)
	_shown.custom_minimum_size.x = 18.0
	row.add_child(_button("−", "%s kleiner (−)" % title, -1))
	row.add_child(_make_slider())
	row.add_child(_button("+", "%s größer (+)" % title, 1))
	_show()


## Sets the value without [signal changed].
func set_value(v: float) -> void:
	value = clampf(snappedf(v, _step), _lo, _hi)
	if slider != null:
		slider.set_value_no_signal(value)
	_show()


## One step up ([param direction] 1) or down (−1).
func nudge(direction: int) -> void:
	if _on_step.is_valid():
		_on_step.call(direction)
		return
	set_value(value + _step * direction)
	changed.emit(value)


## Stepper without a slider for a value kept elsewhere: shows [param text], − and + call
## [param on_step] with the direction.
static func stepping(title: String, text: String, on_step: Callable) -> ToolStepper:
	var s := ToolStepper.new(title, 0.0, 1.0, 1.0, 0.0)
	s.slider.visible = false
	s._on_step = on_step
	s._shown.text = text
	return s


## The stepper [param c] (one of its buttons or its slider) belongs to; null if none.
static func of(c: Control) -> ToolStepper:
	var row := c.get_parent()
	return row.get_parent() as ToolStepper if row != null else null


func _show() -> void:
	var text := str(roundi(value)) if _step >= 1.0 else ("%.1f" % value).replace(".", ",")
	_shown.text = text + _suffix


func _make_slider() -> HSlider:
	slider = HSlider.new()
	slider.min_value = _lo
	slider.max_value = _hi
	slider.step = _step
	slider.value = value
	slider.focus_mode = Control.FOCUS_NONE
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.custom_minimum_size = Vector2(36.0, 10.0)
	UiTheme.thin_slider(slider)
	slider.value_changed.connect(
		func(v: float) -> void:
			value = v
			_show()
			changed.emit(v)
	)
	return slider


func _button(text: String, tip: String, direction: int) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(12.0, 12.0)
	b.add_theme_font_size_override("font_size", 6)
	b.add_theme_color_override("font_color", NeonMenuStyle.heading_color)
	b.add_theme_stylebox_override("normal", NeonGlassStyle.empty_box(1.0, 0.0))
	b.add_theme_stylebox_override(
		"hover",
		NeonGlassStyle.glass(
			Color(NeonMenuStyle.rim, 0.8), NeonMenuStyle.RADIUS_SMALL, 1.0, 0.0, 0.5
		)
	)
	b.pressed.connect(nudge.bind(direction))
	return b
