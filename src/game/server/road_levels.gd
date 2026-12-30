class_name RoadLevels
extends RefCounted
## Which of several streets above each other a car is on. Every game knows the height of its
## streets itself and puts another player's car on the topmost one, so the server names the
## level only where that would be wrong: in a car park and below a bridge. It takes the height
## from its own streets ([ServerStreets]); a reported one only picks among them.

const NATIVE_BELOW := &"level_below"


## Height of the level at [param at] near the reported height [param y]; NAN = the topmost
## one, or unknown. [param city] null = a server without streets.
static func of(city: CityLife, at: Vector2, y: float) -> float:
	if is_nan(y) or ParkingDecks.covers(at):
		return y
	if city == null or city.vehicles == null:
		return NAN
	var sim: Object = city.vehicles.sim
	if sim == null or not sim.has_method(NATIVE_BELOW):
		return NAN
	return sim.call(NATIVE_BELOW, at, y)
