class_name OwnCarRules
extends RefCounted
## The own car's parking rules, computed in Rust (`OwnCarNative`, `leben/eigenes_auto.rs`):
## getting in, leaving it with its facing, the tow service. Results like [LifeRules]
## (`{leben, fehler, kosten}`); {} without the library.

const NATIVE := &"OwnCarNative"
## Seed of the kerbside spots: server and every game must use the same.
const PARK_SEED := 1616
## The tow service looks this far around home (or the player) for a free kerb spot, in m.
const TOW_RANGE := 300.0
## Type of the own car in the life section (`eauto.rs`).
const CAR_TYPE := "eauto"
## Field of the parked car: [x, z, height] of the place below a bridge it was left at.
const BELOW := "darunter"


static func available() -> bool:
	return ClassDB.class_exists(NATIVE)


## The own car of [param life] ({} without one).
static func car(life: Dictionary) -> Dictionary:
	for f: Variant in life.get("fahrzeuge", []):
		if f is Dictionary and str(f.get("typ", "")) == CAR_TYPE:
			return f
	return {}


## The player took another car: the one in [param life] is now a [param typ] and keeps its
## place and charge.
static func change_type(life: Dictionary, typ: StringName) -> void:
	var own := car(life)
	if not own.is_empty():
		own["modell"] = String(typ)


## The car just parked in [param result] stands on the level at [param height] of a car park
## (NAN: none known).
static func set_level(result: Dictionary, height: float) -> void:
	var own := car(result.get("leben", {}))
	own.erase("hoehe")
	if not own.is_empty() and not is_nan(height):
		var at := Vector2(float(own["x"]), float(own["z"]))
		if ParkingDecks.covers(at):
			own["hoehe"] = snappedf(height, 0.01)


## The car just parked in [param result] stands on a street at [param height] with another one
## above it ([RoadLevels]; NAN: there is none).
static func set_below(result: Dictionary, height: float) -> void:
	var own := car(result.get("leben", {}))
	own.erase(BELOW)
	if not own.is_empty() and not is_nan(height):
		own[BELOW] = [own["x"], own["z"], snappedf(height, 0.01)]


## Where the own car stands {x, z, yaw} and, in a car park or below a bridge, `hoehe` (its
## level); {} while it is driven or without one.
static func parked_spot(life: Dictionary) -> Dictionary:
	var f := car(life)
	if f.is_empty() or not bool(f.get("abgestellt", false)):
		return {}
	var out := {"x": float(f["x"]), "z": float(f["z"]), "yaw": float(f.get("yaw", 0.0))}
	if f.get("hoehe") is float and ParkingDecks.covers(Vector2(out["x"], out["z"])):
		out["hoehe"] = f["hoehe"]
	var below: Variant = f.get(BELOW)
	if below is Array and (below as Array).size() == 3:
		var there := Vector2(float(below[0]), float(below[1]))
		if there.distance_to(Vector2(out["x"], out["z"])) < 0.1:  # not towed since
			out["hoehe"] = float(below[2])
	return out


## The owner standing at [param at] gets in.
static func board(life: Dictionary, at: Vector2, now: int) -> Dictionary:
	if not available():
		return {}
	return _parse(
		ClassDB.class_call_static(NATIVE, &"board", JSON.stringify(life), at.x, at.y, now)
	)


## The owner left the car at [param at] facing [param yaw]; [param last] is the last accepted
## position.
static func park_at(
	life: Dictionary, at: Vector2, yaw: float, last: Vector2, now: int
) -> Dictionary:
	if not available():
		return {}
	var text := JSON.stringify(life)
	return _parse(
		ClassDB.class_call_static(NATIVE, &"park_at", text, at.x, at.y, yaw, last.x, last.y, now)
	)


## Makes sure the car stands; a car that never stood goes to [param spot] (x, z, yaw).
static func settle_parked(life: Dictionary, spot: Vector3, now: int) -> Dictionary:
	if not available():
		return {}
	var text := JSON.stringify(life)
	return _parse(
		ClassDB.class_call_static(NATIVE, &"settle_parked", text, spot.x, spot.y, spot.z, now)
	)


## Puts the parked car, which stands in a house, at [param spot] (x, z, yaw), free of charge.
static func resettle(life: Dictionary, spot: Vector3, now: int) -> Dictionary:
	if not available():
		return {}
	var text := JSON.stringify(life)
	return _parse(ClassDB.class_call_static(NATIVE, &"resettle", text, spot.x, spot.y, spot.z, now))


## Tows the car to [param spot] (x, z, yaw); `kosten` is booked from [param cash].
static func tow(life: Dictionary, spot: Vector3, cash: int, now: int) -> Dictionary:
	if not available():
		return {}
	var text := JSON.stringify(life)
	return _parse(
		ClassDB.class_call_static(NATIVE, &"tow", text, spot.x, spot.y, spot.z, cash, now)
	)


## Where the tow service looks: home, else [param player].
static func tow_reference(life: Dictionary, player: Vector2, now: int) -> Vector2:
	if not available():
		return player
	var text := JSON.stringify(life)
	var p: PackedFloat64Array = ClassDB.class_call_static(
		NATIVE, &"tow_reference", text, player.x, player.y, now
	)
	return Vector2(p[0], p[1]) if p.size() == 2 else player


static func tow_price() -> int:
	return int(ClassDB.class_call_static(NATIVE, &"tow_price")) if available() else 0


static func _parse(text: String) -> Dictionary:
	var data: Variant = JSON.parse_string(text)
	return data if data is Dictionary else {}
