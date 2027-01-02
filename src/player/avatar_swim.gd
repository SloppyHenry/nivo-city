class_name AvatarSwim
extends RefCounted
## The figure in the water: wading, swimming, diving, getting out (walking, pulling up or a
## help to the next shore). The rules come from Rust (`SwimNative`); here they meet the
## figure's position, its keys and the water lookup ([WaterQuery]).

## Postures, the same numbers as in Rust and on the network (`haltung`).
enum Posture { DRY, WADE, SWIM, DIVE, FALL, HEADER }

const NATIVE := &"SwimNative"
## Feet below the surface while swimming, and the depth from which one swims (Rust `FLOAT`,
## `CHEST`).
const FLOAT := 0.95
const CHEST := 1.25
## Highest step a wader takes out of the water (Rust `STEP_UP`).
const STEP_UP := 0.55
## Probe ahead of the figure for edges (m).
const AHEAD := 0.6
## ... and for the edge of an indoor basin, whose wall stops the figure half a body before it.
const RIM_AHEAD := 0.45
## Pulling up takes this long (s), first up, then a step onto the edge.
const CLIMB_TIME := 0.9
## Pressing against an edge this long pulls up without the jump key (s).
const PUSH_TO_CLIMB := 0.35
## Pressing on without getting anywhere this long offers the help (s); holding jump this long
## takes it.
const STUCK_AFTER := 4.0
const HELP_HOLD := 1.2

## Changed posture (hints, network, pose).
signal posture_changed(posture: int)
## The help to the shore can be taken now ([member help_offered]).
signal help_changed(offered: bool)

var posture: int = Posture.DRY
## Water at the figure in the last step.
var water := WaterSample.new()
## true while the figure is stuck in the water and holding jump brings it out.
var help_offered := false
## The fall from a quay, bridge or boat into the water.
var fall := FigureFall.new()
## Below the ground there is no water.
var off := false
## The figure holds an underwater scooter ([DiveGear]).
var scooter := false
## Dry ground for the help: `func(x, z, near) -> float` (the figure's own ground).
var ground: Callable = Callable()
## Floor of the room at a point: `func(p: Vector3) -> Variant` (height, null without floor); set
## only while the figure is in a house ([InteriorGame]).
var rim: Callable = Callable()

var _climb_t := -1.0
var _climb_from := Vector3.ZERO
var _climb_to := Vector3.ZERO
var _push := 0.0
var _stuck := 0.0
var _hold := 0.0


func _init(jump: AvatarJump = null) -> void:
	fall.jump = jump


## Hands the figure's ground to the swim and the map's terrain to the water lookup.
func wire(p_ground: Callable, road: RoadHeight) -> void:
	ground = p_ground
	WaterQuery.use_field(road.terrain() as HeightField if road != null else null)


## Street surface at (x, z) near [param near], else the terrain; in the water the bed, where a
## bridge only counts if it is no higher than a step above [param near] (swimming under it).
static func ground_at(x: float, z: float, near: float, road: RoadHeight) -> float:
	var deck := WalkDecks.height_at(x, z, near)
	if not is_nan(deck):
		return deck
	var h := road.height_at(x, z, near)
	if is_nan(h) and not is_inf(near):
		var g := road.ground_at(x, z)
		h = road.height_at(x, z, g)
	var w := WaterQuery.at(Vector3(x, near if is_nan(h) else h, z))
	if w.wet() and (is_nan(h) or h > near + STEP_UP):
		return w.bed
	if is_nan(h):
		h = road.ground_at(x, z)
	var step := DoorSteps.height_at(x, z, near)
	return step if step > h else h


static func available() -> bool:
	return ClassDB.class_exists(NATIVE)


func in_water() -> bool:
	return posture != Posture.DRY


func is_swimming() -> bool:
	return posture == Posture.SWIM or posture == Posture.DIVE


func is_climbing() -> bool:
	return _climb_t >= 0.0


## Comes into the water at [param at] with the feet at height [param y] (out of a sinking car, off
## a boat); returns the height to start from: dives up from below, swims, or falls from above.
func arrive(at: Vector3, y: float) -> float:
	fall.stop()
	var s := WaterQuery.at(at)
	if off or is_nan(y) or not available() or not s.wet() or s.depth < CHEST or at.y >= s.level:
		return at.y
	water = s
	if fall.start(Vector3(at.x, y, at.z), Vector2.ZERO, s):
		_set_posture(Posture.FALL)
		return y
	var float_y := s.level - FLOAT
	if y < float_y - 0.3:
		fall.surface()
		_set_posture(Posture.DIVE)
		return maxf(y, s.bed)
	_set_posture(Posture.SWIM)
	return float_y


func _starts_fall(from: Vector3, to: Vector3, delta: float) -> bool:
	var s := WaterQuery.at(to) if posture == Posture.DRY and delta > 0.0 else WaterSample.new()
	return to.y < s.level and fall.start(from, Vector2(to.x - from.x, to.z - from.z) / delta, s)


## Falling or still under from the fall: [param to] is where the walls let the figure go.
func _falling(from: Vector3, to: Vector3, keys: Dictionary, delta: float) -> Vector3:
	var s := WaterQuery.at(to)
	if not s.wet() and to.y > from.y + STEP_UP:
		fall.block()
		to = from
		s = WaterQuery.at(from)
	var ground_y := to.y
	to.y = fall.step(from.y, s, delta)
	water = s
	if not s.wet():
		if to.y > ground_y:
			return to
		to.y = ground_y
		fall.stop()
		_set_posture(Posture.DRY)
	elif not fall.active:  # back at the surface, or standing in the shallows
		_set_posture(Posture.SWIM if s.depth > CHEST else Posture.WADE)
	elif fall.phase == FigureFall.Phase.AIR:
		_set_posture(Posture.HEADER if fall.head else Posture.FALL)
	else:
		_set_posture(Posture.DIVE if s.depth > CHEST else Posture.WADE)
		if fall.can_swim() and bool(keys.get("down", false)):
			fall.stop()
	return to


## Speed in m/s for walking speed [param walk] ([param fast] = run key).
func speed(walk: float, fast: bool) -> float:
	if posture == Posture.DRY or not available():
		return walk
	if scooter and is_swimming():
		return ClassDB.class_call_static(NATIVE, &"scooter_speed", fast)
	return ClassDB.class_call_static(NATIVE, &"speed", posture, water.depth, walk, fast)


## May the figure jump now? Not swimming, not deeper than the hips.
func can_jump() -> bool:
	return posture == Posture.DRY or posture == Posture.WADE and water.depth < 0.6


## Where the figure ends up after walking from [param from] to [param to] (`to.y` = ground
## there): walls in the water, pulling up, floating and diving, drift.
func resolve(from: Vector3, to: Vector3, dir: Vector2, keys: Dictionary, delta: float) -> Vector3:
	if off or is_climbing():
		return to if off else _climbing(delta)
	if fall.active or _starts_fall(from, to, delta):
		return _falling(Vector3(from.x, from.y + fall.lift(), from.z), to, keys, delta)
	var s := WaterQuery.at(to)
	if rim.is_valid() and HousePools.at(to) != null:
		# Indoors the walls and steps of the basin are solid: they are its real bed.
		s.bed = minf(maxf(s.bed, to.y), s.level)
		s.depth = s.level - s.bed
		var edge: Variant = _rim_ahead(from, s.level, dir) if in_water() else null
		if edge != null:
			return _leave(from, edge, WaterSample.dry((edge as Vector3).y), dir, keys, delta)
	var dry_ahead := not s.wet() or to.y >= s.level
	if (posture == Posture.DRY and dry_ahead) or not available():
		return to
	if in_water() and dry_ahead:
		return _leave(from, to, s, dir, keys, delta)
	_push = 0.0
	return _float(to, from.y, s, keys, delta)


## The edge of an indoor basin right ahead: dry floor just past its outline; null without one.
func _rim_ahead(from: Vector3, level: float, dir: Vector2) -> Variant:
	if dir.length() < 0.3:
		return null
	var way := dir.normalized() * RIM_AHEAD
	var p := Vector3(from.x + way.x, level, from.z + way.y)
	if HousePools.at(p) != null:
		return null
	var y: Variant = rim.call(p)
	return Vector3(p.x, y, p.z) if y != null else null


## Dry ground ahead: walk on, pull up, or stay in the water at a wall.
func _leave(
	from: Vector3, to: Vector3, s: WaterSample, dir: Vector2, keys: Dictionary, delta: float
) -> Vector3:
	var stairs := WaterQuery.near_stairs(to)
	var out: int = ClassDB.class_call_static(
		NATIVE, &"exit", posture, from.y, water.level, to.y, stairs
	)
	if out == 1:
		_set_posture(Posture.DRY)
		water = s
		return to
	_against_edge(out == 2, from, to, dir, keys, delta)
	return from if is_climbing() else _float(from, from.y, water, keys, delta)


## Swimming or wading at [param at] (xz) with the feet now at [param y_now]: height from the
## posture step (from the bank the figure settles into the water), drift of the flow.
func _float(at: Vector3, y_now: float, s: WaterSample, keys: Dictionary, delta: float) -> Vector3:
	water = s
	var r: Vector2 = ClassDB.class_call_static(
		NATIVE,
		&"step",
		y_now,
		posture,
		s.level,
		s.bed,
		bool(keys.get("down", false)),
		bool(keys.get("up", false)),
		delta
	)
	var d: Vector2 = ClassDB.class_call_static(NATIVE, &"drift", int(r.y), s.flow)
	_set_posture(int(r.y))
	return Vector3(at.x + d.x * delta, r.x, at.z + d.y * delta)


func _against_edge(
	climbable: bool, from: Vector3, to: Vector3, dir: Vector2, keys: Dictionary, delta: float
) -> void:
	if dir.length() < 0.3:
		_push = 0.0
		return
	_push += delta
	if climbable and (bool(keys.get("jump", false)) or _push >= PUSH_TO_CLIMB):
		_climb_from = from
		var step := Vector2(to.x - from.x, to.z - from.z).normalized() * AHEAD
		_climb_to = Vector3(to.x + step.x, to.y, to.z + step.y)
		if ground.is_valid():
			_climb_to.y = float(ground.call(_climb_to.x, _climb_to.z, to.y))
		_climb_t = 0.0
		_push = 0.0


func _climbing(delta: float) -> Vector3:
	_climb_t += delta / CLIMB_TIME
	var t := minf(_climb_t, 1.0)
	var up := Vector3(_climb_from.x, _climb_to.y, _climb_from.z)
	var p := _climb_from.lerp(up, minf(t / 0.6, 1.0))
	if t > 0.6:
		p = up.lerp(_climb_to, (t - 0.6) / 0.4)
	if _climb_t >= 1.0:
		_climb_t = -1.0
		_set_posture(Posture.DRY)
		water = WaterQuery.at(_climb_to)
	return p


## Watches for being stuck: pressing on in the water without getting anywhere. Holding jump
## then brings the figure to the nearest dry place; returns that place or null.
func watch(moved: float, dir: Vector2, jump_held: bool, at: Vector3, delta: float) -> Variant:
	var pressing := in_water() and dir.length() > 0.3 and moved < 0.05 * delta * 60.0
	_stuck = _stuck + delta if pressing or (help_offered and in_water()) else 0.0
	var offer := _stuck >= STUCK_AFTER
	if offer != help_offered:
		help_offered = offer
		help_changed.emit(offer)
	_hold = _hold + delta if offer and jump_held else 0.0
	if _hold < HELP_HOLD:
		return null
	_hold = 0.0
	_stuck = 0.0
	help_offered = false
	help_changed.emit(false)
	var spot: Variant = DryGround.nearest(at, ground)
	if spot != null:
		_set_posture(Posture.DRY)
	return spot


func _set_posture(p: int) -> void:
	if p == posture:
		return
	posture = p
	posture_changed.emit(p)
