class_name HudLook
extends RefCounted
## Look of a HUD style (`display.hud_style`): the violet glass of the menus ([NeonMenuBg]) with
## or without glow, or no panels at all. Colours carry meaning and are the same in every style:
## yellow = money and things to look at, green = standing, pink = street reputation; symbols
## are bluish violet like the headings of the menus. All from [NeonPalette].

var framed := true
## Glass of the panels over the running game.
var kind := NeonMenuBg.Kind.HUD
var icon: Color = NeonMenuStyle.heading_color
var money := NeonPalette.NEON_YELLOW
var alert := NeonPalette.NEON_YELLOW
var standing := NeonPalette.NEON_GREEN
var street := NeonPalette.NEON_PINK
var text := NeonPalette.UI_TEXT
var dim := NeonPalette.UI_TEXT_DIM


## The look of [param style] ([enum SettingsOptions.HudStyle]).
static func of(style: int) -> HudLook:
	var look := HudLook.new()
	match style:
		SettingsOptions.HudStyle.NEON:
			look.kind = NeonMenuBg.Kind.HUD_GLOW
		SettingsOptions.HudStyle.SCHLICHT:
			look.framed = false
	return look


## Like [method of], but always with a background (cards and windows need one).
static func framed_of(style: int) -> HudLook:
	var look := HudLook.of(style)
	look.framed = true
	return look
