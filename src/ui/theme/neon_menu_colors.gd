class_name NeonMenuColors
extends RefCounted
## Shader colors of [NeonMenuBg] per look: violet on the left, blue on the right.

static var violet: Color = NeonPalette.NEON_VIOLET.lerp(NeonPalette.NEON_PINK, 0.12)
static var blue: Color = NeonPalette.SCHEME_VIOLET_COOL.lerp(NeonPalette.NEON_CYAN, 0.15)
static var deep: Color = NeonPalette.NIGHT_SKY.lerp(NeonPalette.FOG, 0.2)
static var navy: Color = NeonPalette.NIGHT_SKY.lerp(NeonPalette.SCHEME_VIOLET_COOL, 0.05)


static func of(kind: NeonMenuBg.Kind) -> Dictionary:
	match kind:
		NeonMenuBg.Kind.PANEL:
			return _look(Color(deep, 0.97), Color(navy, 0.97), 0.9, 0.35, 4.0, 1.2)
		NeonMenuBg.Kind.CARD:
			return _look(
				Color(deep.lightened(0.04), 0.75),
				Color(navy.lightened(0.04), 0.75),
				0.45,
				0.0,
				2.0,
				1.0
			)
		NeonMenuBg.Kind.HOVER:
			return _look(
				Color(deep.lerp(violet, 0.18), 0.92),
				Color(navy.lerp(blue, 0.14), 0.92),
				0.9,
				0.15,
				3.0,
				1.0
			)
		NeonMenuBg.Kind.ACTIVE:
			var d := _look(
				Color(violet.darkened(0.12), 0.98),
				Color(violet.lerp(blue, 0.5).darkened(0.28), 0.98),
				1.0,
				0.45,
				3.5,
				1.3
			)
			d["border_a"] = violet.lerp(NeonPalette.MOON, 0.6)
			d["border_b"] = blue.lerp(NeonPalette.MOON, 0.55)
			d["sheen"] = 0.06
			return d
		NeonMenuBg.Kind.HUD:
			return _look(Color(deep, 0.84), Color(navy, 0.84), 0.6, 0.0, 2.0, 1.0)
		NeonMenuBg.Kind.HUD_GLOW:
			return _look(Color(deep, 0.85), Color(navy, 0.85), 0.95, 0.3, 3.0, 1.1)
		NeonMenuBg.Kind.SELECTED:
			var s := _look(
				Color(deep.lerp(violet, 0.2), 0.9),
				Color(navy.lerp(blue, 0.16), 0.9),
				1.0,
				0.3,
				3.0,
				1.2
			)
			s["border_a"] = violet.lerp(NeonPalette.MOON, 0.4)
			s["border_b"] = blue.lerp(NeonPalette.MOON, 0.35)
			return s
		NeonMenuBg.Kind.DISABLED:
			return _look(Color(deep, 0.5), Color(navy, 0.5), 0.25, 0.0, 2.0, 1.0)
		_:
			return _look(Color(deep, 0.94), Color(navy, 0.94), 0.55, 0.0, 2.0, 1.0)


## [param edge]: border opacity, [param glow]: glow opacity.
static func _look(
	fa: Color, fb: Color, edge: float, glow: float, spread: float, width: float
) -> Dictionary:
	return {
		"fill_a": fa,
		"fill_b": fb,
		"border_a": Color(violet, edge),
		"border_b": Color(blue, edge),
		"glow_a": Color(violet, glow),
		"glow_b": Color(blue, glow),
		"glow_spread": spread,
		"border_w": width,
		"sheen": 0.03,
	}
