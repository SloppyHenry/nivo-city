class_name MetroRules
extends RefCounted
## What the server knows about the subway: it computes the trains from its map and clock like
## everyone else, checks that a passenger can be where they say, and measures the way of a
## passenger inside the train instead of over the ground.

## A report may be this far from the server's own result (delay at full speed) in m.
const REACH := 20.0
## A station reaches this far beyond its half length (m).
const STATION_REACH := 15.0
## Distance of two cars in m.
const CAR := 15.0


## Why [param player] may not be where report [param msg] says; "" if nothing is against it.
static func refusal(
	player: PlayerRecord, msg: Dictionary, pos: Vector2, mode: int, now: float
) -> String:
	var no := MovementRules.refusal(player, pos, mode)
	var place := ServerPlace.of(msg.get("ort"))
	if not no.is_empty() or not MetroPlace.is_metro(place):
		return no
	var layout := MetroLayout.active()
	if layout == null:
		return "Hier fährt keine U-Bahn"
	if MetroPlace.is_train(place):
		var at: Variant = train_spot(layout, place, now)
		var near := at is Vector3 and Vector2(at.x, at.z).distance_to(pos) < REACH
		return "" if near else "Nicht in diesem Zug"
	var hall := layout.nearest(pos)
	var d := pos.distance_to(Vector2(hall.xf.origin.x, hall.xf.origin.z))
	return "" if d < hall.length * 0.5 + STATION_REACH else "Hier ist kein Bahnhof"


## Way from the last place of [param player] to [param pos] at place [param raw] in m.
static func way(player: PlayerRecord, pos: Vector2, raw: Variant) -> float:
	var over_ground := player.position.distance_to(pos)
	if not MetroPlace.is_train(player.place):
		return over_ground
	var place := ServerPlace.of(raw)
	if place.get("gebaeude") != player.place["gebaeude"]:
		return over_ground
	return _along(place).distance_to(_along(player.place))


## Who left in a train comes back on the platform next to it; who left in a station that is gone
## stands on the street.
static func land(player: PlayerRecord) -> void:
	if not MetroPlace.is_metro(player.place):
		return
	var layout := MetroLayout.active()
	var hall := layout.nearest(player.position) if layout != null else null
	if hall == null:
		player.place = {}
		return
	var at := hall.xf * platform_spot()
	if not MetroPlace.is_train(player.place):
		var kept := MetroPlace.spot(player.place)
		if kept.distance_to(hall.xf.origin) < hall.length * 0.5 + STATION_REACH:
			at = kept
	player.position = Vector2(at.x, at.z)
	player.place = MetroPlace.in_station(hall.xf.origin, at)


## Where one stands on the platform of a station, seen from its middle.
static func platform_spot() -> Vector3:
	return Vector3(MetroLayout.EDGE + 1.6, MetroLayout.PLATFORM, 0.0)


## Place in the world of someone at [param place] in a train at second [param now]; null if
## there is no such train.
static func train_spot(layout: MetroLayout, place: Dictionary, now: float) -> Variant:
	var id := MetroPlace.numbers(place)
	for line: MetroLayout.Line in layout.lines:
		if line.id == id.x and id.y >= 0 and id.y < line.trains and int(place["stock"]) < line.cars:
			var v: PackedFloat64Array = line.native.call(
				&"carried", id.y, int(place["stock"]), now, MetroPlace.spot(place)
			)
			return Vector3(v[0], v[1], v[2])
	return null


## Place inside the whole train (across, along).
static func _along(place: Dictionary) -> Vector2:
	var p := MetroPlace.spot(place)
	return Vector2(p.x, p.z - CAR * int(place["stock"]))
