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
var _from := INF
var _height := 0.0


## Height of the drawn surface at (x, z) for feet the simulation has at [param y].
func height(x: float, z: float, y: float) -> float:
	var at := Vector2(x, z)
	if at.distance_squared_to(_at) > STEP * STEP or absf(y - _from) > 0.02:
		_at = at
		_from = y
		_height = surface(x, z, y)
	return _height


## What the player's figure walks on at (x, z) near [param y] ([method AvatarSwim.ground_at]);
## [param y] without anything in reach and in the water.
static func surface(x: float, z: float, y: float) -> float:
	if road == null or WaterQuery.at(Vector3(x, y, z)).wet():
		return y
	var h := AvatarSwim.ground_at(x, z, y, road)
	return h if absf(h - y) <= REACH else y


## Whether a figure with its feet at [param feet] stands on the open ground.
static func on_ground(feet: Vector3) -> bool:
	return road != null and absf(surface(feet.x, feet.z, feet.y) - feet.y) <= 0.05
