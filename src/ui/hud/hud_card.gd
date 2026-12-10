class_name HudCard
extends PanelContainer
## A small dark card with one text label in the HUD, for keyboard-driven panels
## (inventory, orders, mini-games). Hidden until opened.

const MARGIN := 8.0
const PAD := 10

var label := Label.new()


## [param right]: in the top right corner instead of the top left.
func _init(card_name: String, width: float, top: float, right := false) -> void:
	name = card_name
	theme = UiTheme.build()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	set_anchors_preset(Control.PRESET_TOP_RIGHT if right else Control.PRESET_TOP_LEFT)
	if right:
		grow_horizontal = Control.GROW_DIRECTION_BEGIN
		offset_left = -MARGIN - width
		offset_right = -MARGIN
	else:
		offset_left = MARGIN
		offset_right = MARGIN + width
	offset_top = top
	var box := StyleBoxFlat.new()
	box.bg_color = Color(NeonPalette.SIGN_PANEL, 0.85)
	box.border_color = NeonPalette.NEON_CYAN
	box.set_border_width_all(1)
	box.set_content_margin_all(PAD)
	add_theme_stylebox_override("panel", box)
	var font := UiFonts.mono()
	if font != null:
		label.add_theme_font_override("font", font)
	label.add_theme_color_override("font_color", NeonPalette.UI_TEXT)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)


## true if [param event] is a fresh press of [param keycode].
static func pressed(event: InputEvent, keycode: Key) -> bool:
	var key := event as InputEventKey
	return key != null and key.pressed and not key.echo and key.physical_keycode == keycode


## The digit 1–9 of a fresh key press, 0 for anything else.
static func digit(event: InputEvent) -> int:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return 0
	var n := int(key.physical_keycode) - int(KEY_0)
	return n if n >= 1 and n <= 9 else 0
