class_name SwimBob
extends RefCounted
## A swimming body rises, sinks and tilts with the waves under it ([WaterChop]); only the shown
## body, the figure's position stays at the level of the water. Basins under a roof are calm.

## Share of the wave height and slope the body takes; how quickly it starts and ends (1/s).
const LIFT := 1.0
const TILT := 1.3
const RATE := 3.0

var _share := 0.0


## Floats [param body] at [param at] (world) facing [param yaw] while [param swimming].
func show_on(body: Node3D, at: Vector3, yaw: float, swimming: bool, delta: float) -> void:
	if body == null or (not swimming and _share == 0.0):
		return
	_share = move_toward(_share, 1.0 if swimming and _open(at) else 0.0, RATE * delta)
	var p := Vector2(at.x, at.z)
	var wind := WaterChop.wind()
	var texel := float(WaveField.FULL.y) / float(WaveField.FULL.x)
	var slope := WaterChop.slope(p, wind, texel) * TILT * _share
	var ahead := Vector2(sin(yaw), cos(yaw))
	body.position.y = WaterChop.height(p, wind, texel) * LIFT * _share
	body.rotation.x = -atan(slope.dot(ahead))
	body.rotation.z = atan(slope.dot(Vector2(ahead.y, -ahead.x)))


static func _open(at: Vector3) -> bool:
	return HousePools.at(at) == null
