extends RefCounted
## Counts AI cars standing on top of each other for `jam_player.gd`: driving through another one
## is allowed for a moment, staying there is not.

## Centres nearer than this (m) are at the same spot.
const NEAR := 0.5
## Looked for every so many seconds.
const EVERY := 5.0

var _next := 0.0
## Seconds without a break at the same spot as another car.
var _since: Dictionary[Vehicle, float] = {}
var _longest := 0.0
var _most := 0


func look(vehicles: Array[Vehicle], t: float) -> void:
	if t < _next:
		return
	_next = t + EVERY
	var now: Dictionary[Vehicle, float] = {}
	for i: int in vehicles.size():
		var a := vehicles[i]
		if StationCars.is_bay_car(a):
			continue
		for k: int in range(i + 1, vehicles.size()):
			var b := vehicles[k]
			if a.position.distance_squared_to(b.position) < NEAR * NEAR:
				for v: Vehicle in [a, b]:
					now[v] = _since.get(v, 0.0) + EVERY
					_longest = maxf(_longest, now[v])
	_since = now
	_most = maxi(_most, now.size())


func _to_string() -> String:
	return "am Ende %d, höchstens %d, längstens %.0f s" % [_since.size(), _most, _longest]
