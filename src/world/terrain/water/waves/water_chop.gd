class_name WaterChop
extends RefCounted
## The wind's own waves on open water as the shaders draw them (water_chop.gdshaderinc, same
## numbers), for what floats on them in the picture: a swimmer rises, sinks and tilts. Only
## for the picture, never for a position anybody else gets to know.

## One wave each: angle to the wind (rad), length (m), share of the height.
const WAVES: Array[Vector3] = [
	Vector3(0.0, 7.3, 1.0), Vector3(0.55, 3.1, 0.42), Vector3(-0.7, 1.9, 0.22)
]
## Height (m) of the longest wave at calm and in a storm.
const CALM := 0.018
const STORM := 0.07
## Speed (m/s) of the longest wave; the shorter ones run as fast as the wave field.
const SWELL_SPEED := 2.2
const WIND_ANGLE := 0.6

## Clock of all water shaders (s), moved on by [WaveField].
static var clock := 0.0


static func wind() -> float:
	return clampf(WeatherView.wind_now, 0.0, 1.0)


static func top(strength: float) -> float:
	return lerpf(CALM, STORM, strength)


## Height (m) of the surface over its level at [param p] (xz).
static func height(p: Vector2, strength: float, texel: float) -> float:
	var out := 0.0
	for w: Vector3 in WAVES:
		out += sin(_phase(p, w, texel)) * w.z
	return out * top(strength)


## Slope of the surface (dh/dx, dh/dz) at [param p].
static func slope(p: Vector2, strength: float, texel: float) -> Vector2:
	var out := Vector2.ZERO
	for w: Vector3 in WAVES:
		var dir := Vector2.from_angle(WIND_ANGLE + w.x)
		out += dir * cos(_phase(p, w, texel)) * w.z * TAU / w.y
	return out * top(strength)


static func _phase(p: Vector2, w: Vector3, texel: float) -> float:
	var dir := Vector2.from_angle(WIND_ANGLE + w.x)
	var along := p.dot(dir)
	var k := TAU / w.y
	var speed := SWELL_SPEED if w.x == 0.0 else speed_of(texel)
	return k * (along - speed * clock) + 1.1 * sin(0.31 * p.dot(dir.orthogonal()) + 0.11 * along)


## Speed (m/s) of waves in a field of [param texel] m per texel.
static func speed_of(texel: float) -> float:
	return sqrt(0.45) * texel / WaveField.STEP
