class_name RemoteSwim
extends RefCounted
## Another player's figure in the water: height and posture from the server's `mitspieler`
## list (`hoehe`, `haltung`); from an older server, which sends neither, the water here
## decides (wading on the bed, swimming at the surface).

## How quickly the shown height follows (1/s).
const RATE := 8.0
const RATE_FALL := 20.0

## Up to this speed (m/s) another swimmer may only be drifting with the flow.
const DRIFT := 0.65
## Reported rise (m) from one report to the next that means pulling up an edge, and how far
## above the swimming height it counts.
const CLIMB_RISE := 0.05
const CLIMB_ABOVE := 0.2

## Reported posture ([enum AvatarSwim.Posture]); -1 = not reported.
var posture := -1
## Reported height of the feet; NAN = not reported.
var reported_y := NAN
## Posture shown now.
var shown: int = AvatarSwim.Posture.DRY
var _pose := SwimMotion.new()
var _rising := false
var _y := NAN
var _water := WaterSample.new()


func report(p_posture: int, y: float) -> void:
	var wet := p_posture >= AvatarSwim.Posture.WADE and p_posture < AvatarSwim.Posture.FALL
	_rising = wet and y > reported_y + CLIMB_RISE
	posture = p_posture
	reported_y = y


## Height of the feet at [param at] (its y is the ground on land) after [param delta] s;
## [param road] tells a bridge over the water from the water itself.
func height(at: Vector3, delta: float, road: RoadHeight) -> float:
	var target := at.y
	var w := WaterQuery.at(at)
	_water = w
	if posture > AvatarSwim.Posture.DRY and not is_nan(reported_y):
		shown = posture
		target = reported_y
	elif posture == -1 and w.wet() and not _on_bridge(road, at, w):
		shown = _guess(w)
		target = w.level - AvatarSwim.FLOAT if shown == AvatarSwim.Posture.SWIM else w.bed
	else:
		shown = AvatarSwim.Posture.DRY
		if posture == shown and not is_nan(reported_y):
			target = reported_y  # on a deck ([WalkDecks])
	if is_nan(_y) or delta <= 0.0 or absf(target - _y) > 4.0:
		_y = target
	else:
		var rate := RATE_FALL if shown >= AvatarSwim.Posture.FALL else RATE
		_y = lerpf(_y, target, 1.0 - exp(-rate * delta))
	return _y


## Water clip of [param body] for the shown posture; lists [param figure] among the bodies in
## the water ([member WaterQuery.bodies]).
func pose(figure: Node3D, body: Avatar, speed: float, delta: float) -> void:
	var w := _water
	if body != null:
		var own := speed if speed > DRIFT or shown == AvatarSwim.Posture.WADE else 0.0
		_pose.update(body.motion, shown, own, w.depth, _climbs(), delta)
	var deep := w.immersion(figure.position.y) if shown != AvatarSwim.Posture.DRY else 0.0
	var under := shown == AvatarSwim.Posture.DIVE and figure.position.y + 1.7 < w.level
	var vel := Vector3(0.0, 0.0, speed).rotated(Vector3.UP, figure.rotation.y)
	WaterQuery.bodies.report(figure, figure.position, vel, deep, w.level, under)
	if body != null:
		WaterQuery.bodies.stroke(figure, figure.rotation.y, _pose.strokes)
		var floats := shown == AvatarSwim.Posture.SWIM and not _climbs()
		var afloat := shown in [AvatarSwim.Posture.SWIM, AvatarSwim.Posture.DIVE] and not _climbs()
		var level := w.level if afloat else NAN
		_pose.bob.show_on(body, figure.position, figure.rotation.y, level, floats, delta)


## Pulling up an edge is not reported: the feet rise above the swimming height.
func _climbs() -> bool:
	if not _rising or shown < AvatarSwim.Posture.SWIM:
		return false
	return not _water.wet() or reported_y > _water.level - AvatarSwim.FLOAT + CLIMB_ABOVE


static func _on_bridge(road: RoadHeight, at: Vector3, w: WaterSample) -> bool:
	var h := road.height_at(at.x, at.z) if road != null else NAN
	return not is_nan(h) and h >= w.level


static func _guess(w: WaterSample) -> AvatarSwim.Posture:
	if w.depth > AvatarSwim.CHEST:
		return AvatarSwim.Posture.SWIM
	return AvatarSwim.Posture.WADE if w.depth > 0.12 else AvatarSwim.Posture.DRY
