class_name CarPose
extends RefCounted
## Puts a car onto the drawn roadway: height, pitch and roll from the four
## wheel contact points, lifted so no wheel sinks in.

## Half track width and half wheelbase (wheel centers from [VehicleParts]) in m.
const HALF_TRACK := 0.8
const HALF_BASE := 1.3
## Allowed for a wheel (m): it may float this high or sink this deep.
const MAX_HOVER := 0.14
const MAX_SINK := 0.045


## (height of the car center, rotation.x, rotation.z) for a car at [param at] facing
## [param yaw]. [param near]: reference height for choosing the level (INF = top surface);
## [param rest]: height of a wheel without a driving surface below, NAN = the terrain.
static func solve(
	road: RoadHeight, at: Vector2, yaw: float, near: float, rest: float = NAN
) -> Vector3:
	var f := Vector2(sin(yaw), cos(yaw)) * HALF_BASE
	var s := Vector2(cos(yaw), -sin(yaw)) * HALF_TRACK
	var h := PackedFloat32Array()
	# Reihenfolge: vorn +x, vorn -x, hinten +x, hinten -x.
	for p: Vector2 in [at + f + s, at + f - s, at - f + s, at - f - s]:
		var y := road.height_at(p.x, p.y, near)
		if is_nan(y):
			y = road.ground_at(p.x, p.y) if is_nan(rest) else rest
		h.append(y)
	var rise := (h[0] + h[1] - h[2] - h[3]) * 0.5
	var lean := (h[0] + h[2] - h[1] - h[3]) * 0.5
	var twist := absf(h[0] - h[1] - h[2] + h[3]) * 0.25
	# Lift until no wheel sinks in; at steps (curb) only so far that none floats.
	var lift := maxf(minf(twist, MAX_HOVER - twist), twist - MAX_SINK)
	var mid := (h[0] + h[1] + h[2] + h[3]) * 0.25 + lift
	return Vector3(mid, -atan2(rise, HALF_BASE * 2.0), atan2(lean, HALF_TRACK * 2.0))
