class_name CameraSqueeze
extends RefCounted
## What the camera on foot does without room behind the figure: it rises and looks down past it;
## with no room above either it moves out beside the shoulder. A figure it still cannot keep
## away from is drawn half transparent.

## Closer behind than this (m) it rises up to [constant RISE].
const CRAMPED := 1.6
const RISE := 1.2
const LOOK_AHEAD := 0.8
## Still closer to the figure than this (m) after rising: look for room at the side.
const NEED := 0.85
## How far beside the figure (m) it tries to go.
const SIDE := 0.8
## A side has to be this much (m) better than staying, or than the side already taken.
const GAIN := 0.15
const SWAP := 0.25
const EASE := 6.0
const FADE := 0.6

## How far to turn the look past the figure (0..1), after [method place].
var weight := 0.0
## How far it has risen and moved out (0..1); eased, so narrow rooms do not make it hop.
var _lift := 0.0
var _out := 0.0
## Side taken: 1 right, -1 left, 0 none.
var _side := 0.0


## Camera position for [param at], [param current] m behind [param pivot] looking along
## [param view]; [param delta] 0 sets it immediately. [param clip] and [param walls] as in
## [method OrbitCamera.follow].
func place(
	pivot: Vector3,
	at: Vector3,
	current: float,
	view: Vector3,
	delta: float,
	clip: Callable,
	walls: FootprintGrid
) -> Vector3:
	var share := 1.0 if delta <= 0.0 else 1.0 - exp(-EASE * delta)
	_lift = lerpf(_lift, clampf(1.0 - current / CRAMPED, 0.0, 1.0), share)
	if _lift > 0.001:
		var up := at + Vector3.UP * RISE * _lift
		at = clip.call(at, up) if clip.is_valid() else up
	var right := Vector3(-view.z, 0.0, view.x).normalized()
	var want := _pick_side(pivot, at, right, clip, walls)
	_out = lerpf(_out, absf(want), share)
	if _out > 0.001:
		var beside := _beside(pivot, at, right * _side, clip, walls)
		at = at.lerp(beside, _out)
	elif want == 0.0:
		_side = 0.0
	weight = maxf(_lift, _out)
	return at


## The side to move out to (1, -1), or 0 to stay behind.
func _pick_side(
	pivot: Vector3, at: Vector3, right: Vector3, clip: Callable, walls: FootprintGrid
) -> float:
	var here := pivot.distance_to(at)
	if here >= NEED:
		return 0.0
	var to_right := pivot.distance_to(_beside(pivot, at, right, clip, walls))
	var to_left := pivot.distance_to(_beside(pivot, at, -right, clip, walls))
	if _side == 0.0:
		_side = 1.0 if to_right >= to_left else -1.0
	elif (to_left - to_right) * _side > SWAP:
		_side = -_side
	var room := to_right if _side > 0.0 else to_left
	return _side if room > here + GAIN else 0.0


static func _beside(
	pivot: Vector3, at: Vector3, way: Vector3, clip: Callable, walls: FootprintGrid
) -> Vector3:
	var to := at + way * SIDE
	to = pivot.lerp(to, OrbitCamera.grid_share(walls, pivot, to))
	return clip.call(pivot, to) if clip.is_valid() else to


## Draws [param figure] half transparent while [param on].
static func fade(figure: Node3D, on: bool) -> void:
	if not on and not figure.has_meta(&"faded"):
		return
	for part: Node in figure.find_children("*", "GeometryInstance3D", true, false):
		(part as GeometryInstance3D).transparency = FADE if on else 0.0
	if on:
		figure.set_meta(&"faded", true)
	else:
		figure.remove_meta(&"faded")
