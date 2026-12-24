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
var _steppers: Dictionary = {}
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
	_stepper(row, "radius", ToolStepper.new("Größe", 4.0, 200.0, 4.0, 40.0, " m"))
	_stepper(row, "staerke", ToolStepper.new("Stärke", 0.1, 4.0, 0.1, 1.0))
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


## Actions of [ToolKeys] that only touch the bar.
func act(name: StringName, arg: int) -> bool:
	if name == &"mode":
		select_mode(arg)
	elif name == &"size":
		nudge_size(arg)
	else:
		return false
	return true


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
	var size := (_steppers["radius"] as ToolStepper).value
	brush_changed.emit(
		_mode.mode, size, (_steppers["staerke"] as ToolStepper).value, _soil.selected
	)


## Keys +/−: brush size one step up or down.
func nudge_size(direction: int) -> void:
	(_steppers["radius"] as ToolStepper).nudge(direction)


func _make_dropdown(parent: Node, items: Array, width: float) -> OptionButton:
	var ob := OptionButton.new()
	ob.focus_mode = Control.FOCUS_NONE
	ob.custom_minimum_size = Vector2(width, 16.0)
	ob.add_theme_font_size_override("font_size", 5)
	ob.add_theme_color_override("font_color", NeonPalette.UI_TEXT)
	var sb := NeonGlassStyle.glass(
		Color(NeonPalette.NEON_VIOLET, 0.45), NeonMenuStyle.RADIUS, 5.0, 2.0, 0.85
	)
	ob.add_theme_stylebox_override("normal", sb)
	ob.add_theme_stylebox_override(
		"hover",
		NeonGlassStyle.glass(Color(NeonMenuStyle.rim, 0.9), NeonMenuStyle.RADIUS, 5.0, 2.0, 0.9)
	)
	ob.add_theme_stylebox_override("pressed", sb)
	for it: Variant in items:
		ob.add_item(str(it))
	ob.item_selected.connect(func(_i: int) -> void: _emit())
	parent.add_child(ob)
	return ob


func _stepper(parent: Node, key: String, s: ToolStepper) -> void:
	parent.add_child(s)
	_steppers[key] = s
	_sliders[key] = s.slider
	s.changed.connect(func(_v: float) -> void: _emit())
