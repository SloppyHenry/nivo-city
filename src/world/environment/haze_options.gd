class_name HazeOptions
extends RefCounted
## What the options `glow` and `fog` write to the [Environment]. Both keep the tuned look of
## [NightLookConfig] at their default. A dark haze on a dark city looks like less light, not
## like fog: above the default the haze therefore catches the city light.

const FOG_DEFAULT: float = GraphicsSettings.DEFAULT_FOG
## Added to the cap of the depth fog at full fog (clear weather takes 30 % off, [WeatherView]).
const FOG_AMOUNT_EXTRA: float = 0.43
## Factor on the depth curve at full fog: close things stay clear, far ones drown in the haze.
## With the flat curve of the default the brighter haze would be an even veil.
const FOG_CURVE_FULL: float = 1.5
## Light in the haze and its share of the sky at full fog.
const FOG_LIGHT_FULL: float = 10.0
const FOG_SKY_FULL: float = 0.45
## Below 1 the light in the haze already shows shortly above the default.
const FOG_LIGHT_RISE: float = 0.6
## Above 1 the glow strength rises faster than the option.
const GLOW_POWER: float = 1.5
## Share of the glow threshold left at the strongest glow: small lights far away join in.
const GLOW_THRESHOLD_FULL: float = 0.55
## Threshold a glow above the default goes to under a closed snow cover: lit snow is brighter
## than any window and would wash the whole picture white.
const GLOW_THRESHOLD_SNOW: float = 1.0

## How far the snow cover is closed, 0..1 ([WeatherView]).
static var snow_closed: float = 0.0


## Writes both options to [param env].
static func apply(env: Environment, graphics: GraphicsSettings, look: NightLookConfig) -> void:
	apply_glow(env, graphics.glow, look)
	env.fog_enabled = graphics.fog > 0.0
	env.fog_density = minf(fog_amount(graphics.fog), 1.0)
	env.fog_depth_curve = fog_curve(graphics.fog, look.fog_depth_curve)
	env.fog_depth_end = ViewRanges.camera_far(graphics.view_distance)
	env.fog_light_color = look.fog_color.lerp(NeonPalette.FOG_LIT, sqrt(_extra(graphics.fog)))
	env.fog_light_energy = fog_light(graphics.fog)
	env.fog_sky_affect = FOG_SKY_FULL * _extra(graphics.fog)


## Writes the option `glow` to [param env]. Under snow it keeps to the default strength.
static func apply_glow(env: Environment, glow: float, look: NightLookConfig) -> void:
	var extra := clampf(glow - 1.0, 0.0, 1.0)
	env.glow_enabled = glow > 0.0
	env.glow_intensity = (
		look.glow_intensity * glow_strength(lerpf(glow, minf(glow, 1.0), snow_closed))
	)
	var clear := look.glow_threshold * lerpf(1.0, GLOW_THRESHOLD_FULL, extra)
	env.glow_hdr_threshold = lerpf(clear, GLOW_THRESHOLD_SNOW, snow_closed * extra)


## Factor on the glow of the look; 1 at the default.
static func glow_strength(glow: float) -> float:
	return pow(glow, GLOW_POWER) if glow > 1.0 else glow


## Cap of the depth fog before the weather, 1 at the default.
static func fog_amount(fog: float) -> float:
	return minf(fog / FOG_DEFAULT, 1.0) + FOG_AMOUNT_EXTRA * _extra(fog)


## Depth curve: [param base] up to the default, then steeper.
static func fog_curve(fog: float, base: float) -> float:
	return base * lerpf(1.0, FOG_CURVE_FULL, _extra(fog))


## Light energy of the haze, 1 up to the default.
static func fog_light(fog: float) -> float:
	return lerpf(1.0, FOG_LIGHT_FULL, pow(_extra(fog), FOG_LIGHT_RISE))


## 0 up to the default setting, 1 at full fog.
static func _extra(fog: float) -> float:
	return clampf((fog - FOG_DEFAULT) / (1.0 - FOG_DEFAULT), 0.0, 1.0)
