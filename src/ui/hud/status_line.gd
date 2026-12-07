class_name StatusLine
extends Label
## HUD lines in the top right: time and cash ("21:30 · 200 CR"), reputation and the running
## shift, read only from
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
	var out := "%s · %d CR" % [clock, state.cash]
	var life := life_text(state.life, LifeRules.unix_now())
	return out if life.is_empty() else out + "\n" + life


## Reputation and shift; the remaining time uses the client's clock (display only).
static func life_text(life: Dictionary, now: int) -> String:
	var ruf: Variant = life.get("ruf")
	if not ruf is Dictionary:
		return ""
	var out := "Ansehen %d · Straße %d" % [ruf.get("ansehen", 0), ruf.get("strassenruf", 0)]
	var shift: Variant = life.get("schicht")
	if shift is Dictionary:
		var left := maxi(int(shift.get("ende", 0)) - now, 0)
		out += "\n%s noch %d:%02d" % [shift.get("name", "?"), left / 60, left % 60]
	return out
