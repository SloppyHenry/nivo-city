class_name WarmGrade
extends RefCounted
## Warm look of the city: a beige tint for the glow haze and a color
## correction curve that pulls midtones and highlights toward beige/peach while
## the shadows stay violet. Pure: builds textures for [NightEnvironment].

## Size of the 1D color correction texture (entries per channel).
const CURVE_WIDTH := 256
## Curve points (input brightness 0..1). Below SHADOW_END the curve is neutral,
## so the dark violet of the night stays untouched.
const SHADOW_END := 0.22
const MID := 0.6
## Targets of the curve on snow nights.
const SNOW_HIGH := Color("f2f6ff")
const SNOW_MID := Color("98a0b0")
const SNOW_GLOW := Color("eef2ff")


## Glow map: a single warm color the whole glow is multiplied with, so the
## haze of the bright windows reads beige instead of white.
## [param cool] 0..1 (snow cover) moves it toward a cold white.
static func glow_tint(cool := 0.0) -> Texture2D:
	var img := Image.create(1, 1, false, Image.FORMAT_RGB8)
	img.fill(NeonPalette.CITY_GLOW_TINT.lerp(SNOW_GLOW, cool))
	return ImageTexture.create_from_image(img)


## Per-channel curve for [member Environment.adjustment_color_correction]:
## neutral in the shadows, warm in the midtones, cream instead of pure white at the top.
## [param cool] 0..1 (snow cover): snow nights look cold, the top turns
## blue-white instead of cream.
static func correction_curve(cool := 0.0) -> Texture2D:
	var gradient := Gradient.new()
	var shadow := Color(SHADOW_END, SHADOW_END, SHADOW_END)
	gradient.set_offset(0, 0.0)
	gradient.set_color(0, Color.BLACK)
	gradient.set_offset(1, 1.0)
	gradient.set_color(1, NeonPalette.CITY_GRADE_HIGH.lerp(SNOW_HIGH, cool))
	gradient.add_point(SHADOW_END, shadow)
	gradient.add_point(MID, NeonPalette.CITY_GRADE_MID.lerp(SNOW_MID, cool))
	var tex := GradientTexture1D.new()
	tex.gradient = gradient
	tex.width = CURVE_WIDTH
	return tex
