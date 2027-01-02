class_name CitizenSwim
extends RefCounted
## A passer-by who fell into the water, as everybody sees it: the clips of falling, swimming
## and climbing out, the splash and the waves ([member WaterQuery.bodies]), and what they
## carried drifting away ([Flotsam]). The simulation decides where they are and what they do
## (Rust [code]crowd_water[/code]); guests only get place and code and fall the same way here.

## Speed (m/s) above which the arms row instead of treading water.
const ROWS := 0.3
## Height (m) of a figure that is under water as a whole.
const TALL := 1.6
## How quickly a guest's figure takes its height in the water and climbs (1/s, m/s).
const RATE := 6.0
const CLIMB_RATE := 1.6

## Height of the feet shown to a guest.
var _y := 0.0
var _vy := 0.0
var _phase := FigureFall.Phase.AIR
var _bob := SwimBob.new()
var _last := Vector3.INF
var _speed := 0.0
## Leaving the water the body still settles this long (s).
var _after := 0.0


static func in_water(code: int) -> bool:
	return code >= CitizenReact.FALL and code <= CitizenReact.ASHORE


## Shows reaction [param code] on [param c], which stands where the simulation has it; called
## after the other poses. The swimmer is made with the first fall.
static func show_on(c: Citizen, code: int, delta: float) -> void:
	if in_water(code):
		if c.swim == null:
			c.swim = CitizenSwim.new()
			c.swim._y = c.position.y
			c.body.let_go(c)
		c.swim._step(c, code, delta)
	elif c.swim != null and not c.swim._dry(c, delta):
		c.swim = null


## Guest: height of the feet of [param c] at [param at] for [param code], from the water here;
## [param shore] is the height of the street.
func height(at: Vector2, code: int, shore: float, delta: float) -> float:
	var w := WaterQuery.at(at)
	if code == CitizenReact.ASHORE or not w.wet():
		_y = move_toward(_y, shore, CLIMB_RATE * delta)
	elif code == CitizenReact.FALL:
		var r: Vector3 = ClassDB.class_call_static(
			FigureFall.NATIVE, &"step", _phase, _y, _vy, w.level, w.bed, false, delta
		)
		_phase = mini(int(r.x), FigureFall.Phase.UNDER) as FigureFall.Phase
		_y = r.y
		_vy = r.z
	else:
		var to := maxf(w.level - AvatarSwim.FLOAT, w.bed)
		_y = lerpf(_y, to, 1.0 - exp(-RATE * delta))
	return _y


func _step(c: Citizen, code: int, delta: float) -> void:
	var w := WaterQuery.at(c.position)
	var vel := Vector3.ZERO
	if delta > 0.0 and _last != Vector3.INF:
		vel = (c.position - _last) / delta
	_last = c.position
	_speed = lerpf(_speed, Vector2(vel.x, vel.z).length(), minf(1.0, 5.0 * delta))
	_after = 1.0
	var deep := w.immersion(c.position.y)
	WaterQuery.bodies.report(c, c.position, vel, deep, w.level, c.position.y + TALL < w.level)
	var clip := _clip(code, deep)
	c.body.swim(clip, SwimMotion.pace(clip, _speed))
	_bob.sink = float(SwimMotion.SINKS.get(clip, 0.0)) if code == CitizenReact.SWIM else 0.0
	var afloat := code == CitizenReact.SWIM and w.wet() and w.depth > AvatarSwim.CHEST
	var level := w.level if afloat else NAN
	_bob.show_on(c.body, c.position, c.rotation.y, level, afloat, delta)


func _clip(code: int, deep: float) -> StringName:
	match code:
		CitizenReact.FALL:
			return SwimClips.FALL if deep <= 0.0 else SwimClips.TREAD
		CitizenReact.ASHORE:
			return SwimClips.CLIMB
	return SwimClips.BREAST if _speed > ROWS else SwimClips.TREAD


## On land again; false once nothing is left to settle.
func _dry(c: Citizen, delta: float) -> bool:
	if _after == 1.0:
		c.body.swim(&"", 1.0)
		WaterQuery.bodies.report(c, c.position, Vector3.ZERO, 0.0, 0.0)
	_after -= delta
	_bob.show_on(c.body, c.position, c.rotation.y, NAN, false, delta)
	return _after > 0.0
