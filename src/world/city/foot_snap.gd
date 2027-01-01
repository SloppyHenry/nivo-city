class_name FootSnap
extends RefCounted
## Puts the feet of a passer-by or an animal on what is drawn: the simulation only knows the
## height of the street between two corners, the surface itself has kerbs, slopes and door
## steps. Looks anew only after [constant STEP] m, so hundreds of figures stay cheap.

const STEP := 0.15
## A surface further from the simulated height is another level (m).
const REACH := 0.4

## Street surface of the city; null without one.
static var road: RoadHeight = null

var _at := Vector2(INF, INF)
var _off := 0.0


## Height of the drawn surface at (x, z) for feet the simulation has at [param y].
func height(x: float, z: float, y: float) -> float:
	var at := Vector2(x, z)
	if at.distance_squared_to(_at) > STEP * STEP:
		_at = at
		_off = surface(x, z, y) - y
	return y + _off


## Street or door step under (x, z) near [param y]; [param y] without one in reach.
static func surface(x: float, z: float, y: float) -> float:
	var h := NAN if road == null else road.height_at(x, z, y)
	var step := DoorSteps.height_at(x, z, y)
	if not is_nan(step) and not step <= h:
		h = step
	return h if absf(h - y) <= REACH else y
