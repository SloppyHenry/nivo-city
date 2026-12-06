class_name StatusLine
extends Label
## HUD line in the top right: time and cash ("21:30 · 200 CR"), read only from
## [ClientState]. Empty until the server has answered.

## Space at the top edge; the frame rate display sits above it.
const TOP := 18.0
const MARGIN := 8.0
const WIDTH := 160.0
const HEIGHT := 18.0


func _init() -> void:
	name = "StatusLine"
	theme = UiTheme.build()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	offset_left = -MARGIN - WIDTH
	offset_right = -MARGIN
	offset_top = TOP
	offset_bottom = TOP + HEIGHT
	horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var font := UiFonts.mono()
	if font != null:
		add_theme_font_override("font", font)
	add_theme_color_override("font_color", NeonPalette.UI_TEXT)
	add_theme_color_override("font_outline_color", NeonPalette.NIGHT_SKY)
	add_theme_constant_override("outline_size", 4)


## Shows snapshot [param state].
func show_state(state: ClientState) -> void:
	text = line(state)


## The display text for [param state].
static func line(state: ClientState) -> String:
	if not state.welcomed:
		return ""
	var clock := SaveGame.clock_text(SaveGame.clock_hours(state.clock_seconds))
	return "%s · %d CR" % [clock, state.cash]
