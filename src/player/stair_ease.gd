class_name StairEase
extends RefCounted
## Smooths what is seen on stairs: the figure stands on the next step at once (collision),
## the visible body and the camera follow within a moment. Ramps need no smoothing.

## How quickly body and camera catch up (per second).
const RATE := 20.0
## Never further from the real place than this (m).
const LIMIT := 0.35
## Higher changes are a jump to another place (fall, teleport), not a step (m).
const STEP_MAX := 0.6
## Up to this slope the height counts as a ramp and is shown as it is.
const RAMP := 1.0

## Offset of the visible body from the real height (m).
var offset := 0.0
## Did the last step change [member offset]?
var moved := false


## After a move by [param way] within [param delta] seconds. In the water ([param wet]) the
## figure rises and sinks for real, nothing is smoothed.
func step(way: Vector3, delta: float, wet := false) -> void:
	if wet:
		reset()
		return
	var before := offset
	_ease(way, delta)
	moved = offset != before


func reset() -> void:
	moved = offset != 0.0
	offset = 0.0


## Puts [param body] at [param base] plus the offset, if the last step changed that.
func show_on(body: Node3D, base: float) -> void:
	if moved and body != null:
		body.position.y = base + offset


func _ease(way: Vector3, delta: float) -> void:
	offset *= exp(-RATE * delta)
	if absf(way.y) > STEP_MAX:
		offset = 0.0
		return
	var ramp := Vector2(way.x, way.z).length() * RAMP
	var jerk := way.y - clampf(way.y, -ramp, ramp)
	offset = clampf(offset - jerk, -LIMIT, LIMIT)
	if absf(offset) < 0.001:
		offset = 0.0
