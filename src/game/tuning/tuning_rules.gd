class_name TuningRules
extends RefCounted
## Thin bridge to the tuning rules in Rust (`TuningNative`, native/rust/src/leben/tuning.rs and
## tuning_garage.rs): build plan, prices, driving values and the player's garage. Without the
## library every car stays factory-built.

const NATIVE := &"TuningNative"
const UNAVAILABLE_TEXT := "Tuning ist auf diesem Server nicht verfügbar"

## Driving factors of the factory car (see `Fahrwerte`).
const FACTORY_VALUES: Dictionary = {
	"beschleunigung": 1.0,
	"hoechst": 1.0,
	"bremse": 1.0,
	"lenkung": 1.0,
	"haftung": 1.0,
	"verbrauch": 1.0,
	"akku": 1.0,
	"ladeleistung": 1.0,
	"hoehe_m": 0.0,
	"rad": 1.0,
}


static func available() -> bool:
	return ClassDB.class_exists(NATIVE)


## The factory plan.
static func factory() -> Dictionary:
	if not available():
		return {"zoll": 1, "hoehe": 4}
	return _parse(ClassDB.class_call_static(NATIVE, &"werk"))


## [param raw] with defaults for missing or broken fields.
static func sanitize(raw: Variant) -> Dictionary:
	if not raw is Dictionary or not available():
		return factory()
	return _parse(ClassDB.class_call_static(NATIVE, &"sanitize", JSON.stringify(_whole(raw))))


## Vehicle type of [param plan]; plans without one are the first car of every player.
static func car_type(plan: Dictionary) -> StringName:
	var typ := str(plan.get("modell", ""))
	return VehicleModels.PLAYER_TYPE if typ.is_empty() else StringName(typ)


## Cars the workshop sells as [[type, price], …]; the first one belongs to everybody.
static func cars() -> Array:
	var none := [[String(VehicleModels.PLAYER_TYPE), 0]]
	if not available():
		return none
	var data: Variant = JSON.parse_string(str(ClassDB.class_call_static(NATIVE, &"cars")))
	return _whole(data) if data is Array else none


## All vinyl motifs with names, groups, prices and colours ([VinylList]); {} without the library.
static func vinyls() -> Dictionary:
	return _parse(ClassDB.class_call_static(NATIVE, &"vinyls")) if available() else {}


## Parts with their own name and price: [{id, name_de, name_en, preis}, …].
static func parts() -> Array:
	var none: Array = []
	if not available():
		return none
	var data: Variant = JSON.parse_string(str(ClassDB.class_call_static(NATIVE, &"parts")))
	return data if data is Array else none


## Highest step of the rim size that fits car [param typ].
static func biggest_rim(typ: StringName) -> int:
	return int(ClassDB.class_call_static(NATIVE, &"biggest_rim", str(typ))) if available() else 5


## Turns the active plan [param old] into [param wish], maybe another car: `{kosten, garage}`
## with the garage afterwards.
static func swap(old: Dictionary, garage: Dictionary, wish: Dictionary) -> Dictionary:
	if not available():
		return {"kosten": 0, "garage": garage}
	return _parse(
		ClassDB.class_call_static(
			NATIVE,
			&"swap",
			JSON.stringify(_whole(old)),
			JSON.stringify(_whole(garage)),
			JSON.stringify(_whole(wish))
		)
	)


## The garage [param raw] beside the active plan [param active] without unknown cars.
static func sanitize_garage(active: Variant, raw: Variant) -> Dictionary:
	if not raw is Dictionary or not available():
		return {}
	var plan: Dictionary = active if active is Dictionary else {}
	var texts := [JSON.stringify(_whole(plan)), JSON.stringify(_whole(raw))]
	return _parse(ClassDB.class_call_static(NATIVE, &"sanitize_garage", texts[0], texts[1]))


## "" if [param plan] may be built, otherwise the reason for the player.
static func problem(plan: Dictionary) -> String:
	if not available():
		return UNAVAILABLE_TEXT
	return str(ClassDB.class_call_static(NATIVE, &"check", JSON.stringify(plan)))


## CR for changing [param old] into [param wish].
static func cost(old: Dictionary, wish: Dictionary) -> int:
	if not available():
		return 0
	return int(
		ClassDB.class_call_static(NATIVE, &"cost", JSON.stringify(old), JSON.stringify(wish))
	)


## Driving factors of [param plan] for [CarPhysics] and the battery.
static func values(plan: Dictionary) -> Dictionary:
	if not available():
		return FACTORY_VALUES.duplicate()
	var out := _parse(ClassDB.class_call_static(NATIVE, &"values", JSON.stringify(plan)))
	return out if not out.is_empty() else FACTORY_VALUES.duplicate()


## Parses Rust's answer; whole numbers become ints again (JSON gives floats, and Rust
## refuses `0.0` for a step index on the next call).
static func _parse(text: Variant) -> Dictionary:
	var data: Variant = JSON.parse_string(str(text))
	return _whole(data) if data is Dictionary else {}


static func _whole(v: Variant) -> Variant:
	if v is Dictionary:
		var out := {}
		for key: Variant in v:
			out[key] = _whole(v[key])
		return out
	if v is Array:
		return (v as Array).map(_whole)
	if v is float and is_equal_approx(v, roundf(v)) and absf(v) < 1e9:
		return int(v)
	return v
