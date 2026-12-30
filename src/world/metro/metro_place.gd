class_name MetroPlace
extends RefCounted
## Places below the ground as they go over the network and into the save game, two more forms of
## [ServerPlace]: a station (`lage` = place in the world) and a car of a train (`stock` = car,
## `lage` = place in the car). Everybody computes where the train is.

const STATION := "ubahn/bahnhof@"
const TRAIN := "ubahn/zug@"
const SPOT := "lage"
## Inside of a car with its doorways (half width, height, half length) in m.
const CAR_ROOM := Vector3(2.2, 4.0, 7.6)
const MAX_HEIGHT := 200.0


static func in_station(hall: Vector3, at: Vector3) -> Dictionary:
	var id := "%s%d,%d" % [STATION, roundi(hall.x), roundi(hall.z)]
	return {"gebaeude": id, "stock": 0, SPOT: _list(at)}


static func in_train(line: int, train: int, car: int, at: Vector3) -> Dictionary:
	return {"gebaeude": "%s%d,%d" % [TRAIN, line, train], "stock": car, SPOT: _list(at)}


static func is_metro(place: Dictionary) -> bool:
	return is_train(place) or String(place.get("gebaeude", "")).begins_with(STATION)


static func is_train(place: Dictionary) -> bool:
	return String(place.get("gebaeude", "")).begins_with(TRAIN)


## How many cars further [param b] is than [param a] in the same train; 0 elsewhere.
static func cars_between(a: Dictionary, b: Dictionary) -> int:
	if not is_train(a) or a["gebaeude"] != b.get("gebaeude"):
		return 0
	return int(b["stock"]) - int(a["stock"])


## [param place] with the checked `lage` from [param raw]; {} if that is missing or nonsense.
static func with_spot(place: Dictionary, raw: Variant) -> Dictionary:
	if not raw is Array or (raw as Array).size() != 3:
		return {}
	for v: Variant in raw as Array:
		if not (v is float or v is int) or not is_finite(float(v)):
			return {}
	var p := Vector3(float(raw[0]), float(raw[1]), float(raw[2]))
	var room := CAR_ROOM if is_train(place) else Vector3(SaveGame.LIMIT, MAX_HEIGHT, SaveGame.LIMIT)
	if absf(p.x) > room.x or absf(p.y) > room.y or absf(p.z) > room.z:
		return {}
	return place.merged({SPOT: _list(p)}, true)


## Place in the world (station) or in the car (train).
static func spot(place: Dictionary) -> Vector3:
	var v: Array = place.get(SPOT, [0.0, 0.0, 0.0])
	return Vector3(float(v[0]), float(v[1]), float(v[2]))


## The two numbers of the id: station x and z, or line and train.
static func numbers(place: Dictionary) -> Vector2i:
	var at := String(place.get("gebaeude", "")).get_slice("@", 1).split(",")
	return Vector2i(int(at[0]), int(at[1])) if at.size() == 2 else Vector2i(-1, -1)


static func _list(p: Vector3) -> Array:
	return [snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)]
