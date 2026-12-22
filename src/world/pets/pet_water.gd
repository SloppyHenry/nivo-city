class_name PetWater
extends RefCounted
## A pet by the water (rules: `SwimNative.pet`, Rust): wades in the shallows, a dog swims
## along, other pets wait on the shore where they last stood dry. Never below the ground.

## Pets that swim ([member PetFollower.shown] `art` starting with this).
const SWIMMERS: Array[String] = ["hund"]
## Body height of a pet of size 1 (m).
const HEIGHT := 0.5
## How fast the shown pet walks back from its waiting spot (m/s).
const CATCH_UP := 4.0

var _dry := Vector3.INF
var _shown := Vector3.INF
## Last posture: 0 dry or wading, 2 swimming, -1 waiting on the shore.
var posture := 0


## Where the pet with walk target [param at] stands while its figure stands at [param feet];
## unchanged ([param at] at the figure's height) as long as no water is near.
func place(at: Vector2, feet: Vector3, art: String, size: float, delta: float) -> Vector3:
	var w := WaterQuery.at(at)
	var fig := WaterQuery.at(feet)
	var want := Vector3(at.x, feet.y, at.y)
	if (w.wet() or fig.wet()) and ClassDB.class_exists(AvatarSwim.NATIVE):
		var swimmer := SWIMMERS.any(func(s: String) -> bool: return art.begins_with(s))
		var r: Vector2 = ClassDB.class_call_static(
			AvatarSwim.NATIVE, &"pet", w.level, w.bed, HEIGHT * size, swimmer
		)
		posture = int(r.y)
		want.y = r.x
		if posture < 0:
			want = _dry if _dry != Vector3.INF else Vector3(at.x, w.bed, at.y)
	else:
		posture = 0
	if posture == 0 and not w.wet():
		_dry = want
	var calm := not w.wet() and not fig.wet() and _shown.distance_to(want) < 0.5
	if _shown == Vector3.INF or delta <= 0.0 or calm:
		_shown = want
	else:
		_shown = _shown.move_toward(want, maxf(CATCH_UP * delta, _shown.distance_to(want) * 0.2))
	return _shown
