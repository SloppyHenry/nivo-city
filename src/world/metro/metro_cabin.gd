class_name MetroCabin
extends RefCounted
## Open windows and taken seats of all trains as the server told last ([MetroDesk]).

const NATIVE := &"MetroCabins"

## By "line,train": open windows (car -> mask) and seats ([car, seat, player]).
static var _windows: Dictionary[String, Dictionary] = {}
static var _seats: Dictionary[String, Array] = {}


static func forget() -> void:
	_windows.clear()
	_seats.clear()


## Takes over the state [param msg] ([constant MetroMessage.UBAHN_STAND]).
static func take(msg: Dictionary) -> void:
	if int(msg["alle"]) == 1:
		forget()
	for train: Variant in msg["zuege"] as Array:
		if not train is Dictionary:
			continue
		var key := _key(int(train.get("linie", -1)), int(train.get("zug", -1)))
		var open := {}
		var list: Array = train.get("fenster", [])
		for i: int in range(0, list.size() - 1, 2):
			open[int(list[i])] = int(list[i + 1])
		_windows[key] = open
		_seats[key] = (train.get("sitze", []) as Array).filter(
			func(s: Variant) -> bool: return s is Array and (s as Array).size() == 3
		)


## Open windows of a car, one bit each.
static func mask(line: int, train: int, car: int) -> int:
	return int((_windows.get(_key(line, train), {}) as Dictionary).get(car, 0))


## Seats in a car that others than [param own] have.
static func taken(line: int, train: int, car: int, own: String) -> PackedInt32Array:
	var out := PackedInt32Array()
	for s: Array in _seats.get(_key(line, train), []):
		if int(s[0]) == car and str(s[2]) != own:
			out.append(int(s[1]))
	return out


## [car, seat] of [param player] in a train, [] without one.
static func seat_of(line: int, train: int, player: String) -> Array:
	for s: Array in _seats.get(_key(line, train), []):
		if str(s[2]) == player:
			return [int(s[0]), int(s[1])]
	return []


## What the use key does at [param at] ([constant MetroMessage.SEAT] or
## [constant MetroMessage.SASH] and its number), empty for nothing.
static func usable(
	train: MetroTrain, car: int, at: Vector3, own: String, seated: bool
) -> PackedInt32Array:
	var others := taken(train.line.id, train.index, car, own)
	return ClassDB.class_call_static(NATIVE, &"usable", car, train.cars.size(), at, others, seated)


## Hips on seat [param i] in the car (x, z); null without such a seat.
static func seat_spot(car: int, cars: int, i: int) -> Variant:
	var v: PackedFloat64Array = ClassDB.class_call_static(NATIVE, &"seat", car, cars, i)
	return null if v.is_empty() else Vector2(v[0], v[1])


static func _key(line: int, train: int) -> String:
	return "%d,%d" % [line, train]
