class_name FigureFall
extends RefCounted
## A figure falling into the water (rules: `FigureFallNative`, Rust): over the edge of a quay or
## a bridge with the speed it ran at, feet first with flailing arms or, jumped on purpose, head
## first; under water and up again. Used by [AvatarSwim].

const NATIVE := &"FigureFallNative"
enum Phase { AIR, UNDER, DONE }

## The figure's jump; a fall in the middle of it goes on from there.
var jump: AvatarJump
var active := false
var head := false
var phase: int = Phase.AIR
## Set in the step the fall begins and the one of the impact (m/s); read by [AvatarController].
var began := false
var hit := 0.0
var _vy := 0.0
var _lift := 0.0
var _flat := Vector2.ZERO


static func available() -> bool:
	return ClassDB.class_exists(NATIVE)


## Starts if a figure at [param from] moving at [param flat] m/s comes over water [param s] far
## enough below; true if it did.
func start(from: Vector3, flat: Vector2, s: WaterSample) -> bool:
	if not available() or not s.wet():
		return false
	var y := from.y + (jump.height if jump != null else 0.0)
	if not ClassDB.class_call_static(NATIVE, &"falls", y, s.level, s.bed):
		return false
	var jumped := jump != null and not jump.grounded()
	head = ClassDB.class_call_static(NATIVE, &"header", jumped, y, s.level, s.bed, flat.length())
	_vy = jump.velocity() if jumped else 0.0
	_flat = flat
	_lift = y - from.y
	phase = Phase.AIR
	active = true
	began = true
	hit = 0.0
	return true


## Under water already (out of a sunken car): only up to the surface.
func surface() -> void:
	active = true
	head = false
	phase = Phase.UNDER
	_vy = 0.0
	_lift = 0.0
	_flat = Vector2.ZERO


## Height (m) a jump had lifted the figure when the fall began; once, then 0.
func lift() -> float:
	var l := _lift
	_lift = 0.0
	return l


func stop() -> void:
	active = false
	_flat = Vector2.ZERO


## Way along the ground in the next step: falling the own one, else [param wish].
func way(delta: float, wish: Vector2) -> Vector3:
	var w := _flat * delta if active else wish
	return Vector3(w.x, 0.0, w.y)


## Against a wall: straight down from here.
func block() -> void:
	_flat = Vector2.ZERO


## New height of the feet, from [param y].
func step(y: float, s: WaterSample, delta: float) -> float:
	hit = 0.0
	var level := s.level
	var speed := Vector2(_flat.length(), _vy).length()
	var r: Vector3 = ClassDB.class_call_static(
		NATIVE, &"step", phase, y, _vy, level, s.bed, head, delta
	)
	if phase == Phase.AIR and int(r.x) == Phase.UNDER:
		hit = speed
	phase = int(r.x)
	_vy = r.z
	if phase == Phase.UNDER:
		_flat *= float(ClassDB.class_call_static(NATIVE, &"slowed", delta))
	elif phase == Phase.DONE:
		stop()
	return r.y


## Slow enough under water to swim on.
func can_swim() -> bool:
	return phase == Phase.UNDER and _vy > -1.0


## Was the impact hard enough to leave the figure dazed?
func dazed() -> bool:
	return hit > 0.0 and bool(ClassDB.class_call_static(NATIVE, &"dazed", hit))
