class_name HudLook
extends RefCounted
## Colours of a HUD style (`display.hud_style`), all from [NeonPalette].
## NEON: one neon colour per meaning, with glow. GEDAEMPFT: the same frames in one calm colour,
## colour only where it means something (money). SCHLICHT: no frames, outlined text.

var framed := true
## Glow around frames in pixels (0 = none).
var glow := 0
var panel_alpha := 0.85
var profile := NeonPalette.NEON_VIOLET
var wallet := NeonPalette.NEON_YELLOW
var goals := NeonPalette.NEON_CYAN
var shift := NeonPalette.NEON_GREEN
var standing := NeonPalette.NEON_GREEN
var street := NeonPalette.NEON_PINK
var money := NeonPalette.NEON_YELLOW
var text := NeonPalette.UI_TEXT
var dim := NeonPalette.UI_TEXT_DIM


## The look of [param style] ([enum SettingsOptions.HudStyle]).
static func of(style: int) -> HudLook:
	var look := HudLook.new()
	match style:
		SettingsOptions.HudStyle.NEON:
			look.glow = 3
		SettingsOptions.HudStyle.SCHLICHT:
			look.framed = false
		_:
			look.panel_alpha = 0.72
			var calm := NeonPalette.SIDEWALK_JOINT
			look.profile = calm
			look.wallet = calm
			look.goals = calm
			look.shift = calm
			look.standing = NeonPalette.WATER_SPARK
			look.street = NeonPalette.WATER_SPARK
	return look
