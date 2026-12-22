class_name SwimPose
extends RefCounted
## Simple swimming look made in code until real clips exist: the body tips forward around the
## chest and lies in the water (crawl: the walk clip moves arms and legs), treading water it
## stays upright; diving it points head down or up with the way it moves. Back on land
## everything returns to the plain walk.

## Pivot of the tilt above the feet (chest), m.
const PIVOT := 1.0
## Tilt forward in rad: crawling, treading water, diving down, diving up, diving level.
const LYING := 1.3
const TREADING := 0.2
const DOWN := 1.9
const UP := 0.9
const LEVEL := 1.45
## How quickly the tilt follows (1/s).
const RATE := 5.0
## Bobbing while treading water: height (m) and speed (rad/s).
const BOB := 0.04
const BOB_RATE := 2.2

var tilt := 0.0
var _t := 0.0


## Tilts [param body] for [param posture] ([enum AvatarSwim.Posture]) moving at [param speed]
## m/s and [param rise] m/s upwards.
func update(body: Node3D, posture: int, speed: float, rise: float, delta: float) -> void:
	_t += delta
	var want := target(posture, speed, rise)
	tilt = lerpf(tilt, want, 1.0 - exp(-RATE * delta)) if delta > 0.0 else want
	if absf(tilt) < 0.002 and want == 0.0:
		tilt = 0.0
	var basis := Basis(Vector3.RIGHT, tilt)
	var pivot := Vector3(0.0, PIVOT, 0.0)
	var bob := 0.0
	if posture == AvatarSwim.Posture.SWIM and speed < 0.2:
		bob = sin(_t * BOB_RATE) * BOB
	body.transform = Transform3D(basis, pivot - basis * pivot + Vector3(0.0, bob, 0.0))


static func target(posture: int, speed: float, rise: float) -> float:
	match posture:
		AvatarSwim.Posture.SWIM:
			return LYING if speed > 0.2 else TREADING
		AvatarSwim.Posture.DIVE:
			if rise < -0.3:
				return DOWN
			if rise > 0.3:
				return UP
			return LEVEL
		_:
			return 0.0
