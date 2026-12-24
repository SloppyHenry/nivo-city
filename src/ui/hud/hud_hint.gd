class_name HudHint
extends Node
## Shows the key hint label as a row of key caps ([KeyCap]) above the hotbar (the label text stays hidden) and
## fades it out a few seconds after the text last changed (a new mode or device shows it again).

const SHOW_SECONDS := 6.0
const FADE_SECONDS := 1.0
const SIZE := 7
## Bottom edge of the bar above the hotbar, in UI pixels from the bottom.
const ABOVE_HOTBAR := 44.0

var _label: Label
var _row: PanelContainer
var _text := ""
var _since := 0.0


## Hides the plain text of [param label] and draws its entries as key caps.
static func attach(label: Label) -> void:
	var hint := HudHint.new()
	hint.name = "HudHint"
	hint._label = label
	label.add_child(hint)
	label.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	label.self_modulate = Color(1, 1, 1, 0)


func _process(delta: float) -> void:
	if _label.text != _text:
		_text = _label.text
		_since = 0.0
		_rebuild()
	_since += delta
	var alpha := clampf((SHOW_SECONDS + FADE_SECONDS - _since) / FADE_SECONDS, 0.0, 1.0)
	_label.modulate.a = alpha
	if _row != null:
		var free := _label.is_visible_in_tree() and not MouseCapture.blocked(get_tree())
		_row.modulate.a = alpha if free else 0.0


func _rebuild() -> void:
	if _row != null:
		_row.queue_free()
	_row = HudParts.glass(
		HudLook.of(Settings.data.display.hud_style), NeonMenuStyle.RADIUS_WINDOW, Vector2(6, 3)
	)
	_row.add_child(KeyCap.row(_text, SIZE))
	# Zero size: it grows to its content once in the tree (sizes measured before are wrong).
	_row.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_row.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_row.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_row.offset_bottom = -ABOVE_HOTBAR
	_row.offset_top = _row.offset_bottom
	_label.get_parent().add_child.call_deferred(_row)
