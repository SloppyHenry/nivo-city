class_name HudHint
extends Node
## Turns the key hint label into a glass pill like the rest of the HUD and fades it out a few
## seconds after its text last changed (a new mode or device shows it again).

const SHOW_SECONDS := 6.0
const FADE_SECONDS := 1.0

var _label: Label
var _text := ""
var _since := 0.0


## Styles [param label] and watches its text.
static func attach(label: Label) -> void:
	var hint := HudHint.new()
	hint.name = "HudHint"
	hint._label = label
	label.add_child(hint)
	var look := HudLook.of(SettingsOptions.HudStyle.GEDAEMPFT)
	label.add_theme_stylebox_override(
		"normal", HudParts.glass_box(look, look.tile, 6, Vector2(7, 2))
	)
	var font := UiFonts.sans()
	if font != null:
		label.add_theme_font_override("font", font)
	label.add_theme_constant_override("outline_size", 0)
	label.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)


func _process(delta: float) -> void:
	if _label.text != _text:
		_text = _label.text
		_since = 0.0
	_since += delta
	_label.modulate.a = clampf((SHOW_SECONDS + FADE_SECONDS - _since) / FADE_SECONDS, 0.0, 1.0)
