class_name WaveSources
extends RefCounted
## What disturbs the wave field ([WaveField]): every body in the water ([WaterQuery.bodies])
## by its speed and size, bursts when something goes in, under or comes up, and the feet of
## waterfalls. Fast bodies push a bow wave ahead; the wake grows behind them by itself.
## A drop is Vector4(x, z, radius m, strength); positive strength pushes the water down.
## A burst (going in, under, coming up) has a negative radius: the step never weakens it,
## while the steady push of a body fades where the water already stands high.

## Feet of waterfalls: Vector4(x, z, half width, level), filled by [FallsMesh].
static var falls := PackedVector4Array()

## Size of a body (figure = 1); cars and pets set the meta [constant SIZE_META].
const SIZE_META := &"wave_size"
const CAR_SIZE := 2.6
## Strength per step: at rest, per m/s, most; standing figures ring every [constant FINE_S] s.
const BASE := 0.004
const PER_SPEED := 0.006
const TOP_SPEED := 6.0
const FINE_S := 1.3
const FINE := 0.012
## From this speed (m/s) a bow wave runs ahead.
const BOW_FROM := 1.5
## Deeper than this (m) below the surface a diver leaves no rings.
const DEEP_QUIET := 1.2
## Burst strength when going in: base and per m/s falling.
const SPLASH := 0.06
const SPLASH_PER_FALL := 0.03
const SPLASH_TOP := 0.35
## Waterfall feet: drops per fall and step, and strength.
const FALL_DROPS := 2
const FALL_STRENGTH := 0.07

## c² of the step shader (`speed`): waves run sqrt(C2) texels per step.
const C2 := 0.45
## A source moving about as fast as the field's waves keeps feeding its own crest (the field has
## no dispersion that would spread it): near that speed it pushes only this much.
const SONIC_LEAST := 0.25

## Full level (more fall drops).
var full := true
## Wave speed of the field (m/s) at the last gather.
var wave_c := 1.0
## Bursts waiting for the next step.
var _bursts: Array[Vector4] = []
## Hull slots of the last gather ([method WaveHull.slot] pairs), for the step shader.
var hulls: Array[Vector4] = []
## Body id -> seconds until the next fine ring.
var _fine := {}
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	var b := WaterQuery.bodies
	b.entered.connect(_on_entered)
	b.dived.connect(_on_dived)


## Time between two arm strokes (s) at swimming speed [param v] (m/s), as the crawl clip plays.
static func stroke_period(v: float) -> float:
	return 0.6 / clampf(v / 1.2, 0.6, 2.2)


static func size_of(body: Object) -> float:
	if body == null:
		return 1.0
	if body is PlayerCar:
		return CAR_SIZE
	if body is Node and (body as Node).has_meta(SIZE_META):
		return float((body as Node).get_meta(SIZE_META))
	return 1.0


func _on_entered(body: Object, pos: Vector3, velocity: Vector3) -> void:
	burst(pos, velocity, size_of(body))


func _on_dived(body: Object, _under: bool, pos: Vector3) -> void:
	var s := size_of(body)
	_bursts.append(Vector4(pos.x, pos.z, 0.45 * s, SPLASH * s))


## A body of [param size] hits the water at [param pos] with [param velocity].
func burst(pos: Vector3, velocity: Vector3, size: float) -> void:
	var fall := maxf(-velocity.y, 0.0) + Vector2(velocity.x, velocity.z).length() * 0.3
	var s := minf(SPLASH + fall * SPLASH_PER_FALL, SPLASH_TOP) * size
	_bursts.append(Vector4(pos.x, pos.z, 0.5 * size, s))


## The drops of one step of [param dt] s for the field [param grid].
func gather(dt: float, grid: WaveGrid) -> Array[Vector4]:
	var out: Array[Vector4] = []
	for b: Vector4 in _bursts:
		out.append(Vector4(b.x, b.y, -b.z, b.w))
	_bursts.clear()
	hulls.clear()
	wave_c = wave_speed(grid.texel())
	for e: WaterOccupants.Entry in WaterQuery.bodies.entries():
		if not grid.contains(Vector2(e.pos.x, e.pos.z), -WaveHull.of(e.body).x):
			continue
		if WaveHull.of(e.body) != Vector3.ZERO:
			_hull(out, e, dt)
		else:
			moving(out, e, dt)
	_falls(out, grid)
	return out


## Speed (m/s) of waves in a field of [param texel] m.
static func wave_speed(texel: float) -> float:
	return sqrt(C2) * texel / WaveField.STEP


## Share of the push of a source at [param v] m/s in a field whose waves run [param c] m/s.
static func sonic(v: float, c: float) -> float:
	return lerpf(SONIC_LEAST, 1.0, smoothstep(0.0, 0.5, absf(v / maxf(c, 0.01) - 1.0)))


## Drops of one body [param e]: pushing water aside while moving, fine rings while standing.
func moving(out: Array[Vector4], e: WaterOccupants.Entry, dt: float) -> void:
	var body := e.body
	var pos := e.pos
	var velocity := e.velocity
	var immersion := e.immersion
	var under := e.under
	var size := size_of(body)
	var flat := Vector2(velocity.x, velocity.z)
	var v := minf(flat.length(), TOP_SPEED)
	var calm := 1.0
	if under:
		calm = clampf(1.0 - immersion / DEEP_QUIET, 0.0, 1.0) * 0.4
		if calm <= 0.0:
			return
	var r := 0.18 + 0.28 * size
	calm *= sonic(v, wave_c) if v >= 0.25 else 1.0
	if v < 0.25:
		_standing(out, body, pos, r, size * calm, dt)
		return
	out.append(Vector4(pos.x, pos.z, r, (BASE + PER_SPEED * v) * size * calm))
	if v > BOW_FROM:
		var ahead := flat.normalized() * r * 1.6
		var bow := -(v - BOW_FROM) * PER_SPEED * 0.6 * size * calm
		out.append(Vector4(pos.x + ahead.x, pos.z + ahead.y, r * 0.8, bow))


## Drops and shader slot of a boat or ship: along its hull, fine rings at bow and stern at rest.
func _hull(out: Array[Vector4], e: WaterOccupants.Entry, dt: float) -> void:
	var hull := WaveHull.of(e.body)
	var dir := WaveHull.heading(e.body, e.velocity)
	var v := Vector2(e.velocity.x, e.velocity.z).length()
	if hulls.size() < WaveHull.MOST * 2:
		hulls.append_array(WaveHull.slot(e.pos, dir, hull))
	if v < 0.25:
		var k := _rng.randf_range(-0.5, 0.5)
		var p := e.pos + Vector3(dir.x, 0, dir.y) * hull.x * k
		_standing(out, e.body, p, hull.y * 0.4, hull.y * 0.5, dt)
		return
	out.append_array(WaveHull.drops(e.pos, dir, hull, v, sonic(v, wave_c)))


func _standing(
	out: Array[Vector4], body: Object, pos: Vector3, r: float, size: float, dt: float
) -> void:
	var id := body.get_instance_id() if body != null else 0
	var t := float(_fine.get(id, 0.0)) - dt
	if t <= 0.0:
		t = FINE_S * _rng.randf_range(0.7, 1.3)
		out.append(Vector4(pos.x, pos.z, r * 0.7, FINE * size))
	_fine[id] = t


func _falls(out: Array[Vector4], grid: WaveGrid) -> void:
	var n := FALL_DROPS if full else 1
	for f: Vector4 in falls:
		if not grid.contains(Vector2(f.x, f.y)) or absf(f.w - grid.level) > WaveGrid.SAME_LEVEL:
			continue
		for i: int in n:
			var at := Vector2.from_angle(_rng.randf() * TAU) * f.z * sqrt(_rng.randf())
			out.append(Vector4(f.x + at.x, f.y + at.y, 0.4, FALL_STRENGTH * _rng.randf()))


## Clears the waterfall feet (rebuild of the water).
static func clear_falls() -> void:
	falls = PackedVector4Array()
