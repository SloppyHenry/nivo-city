class_name TuningRules
extends RefCounted
## Thin bridge to the tuning rules in Rust (`TuningNative`, native/rust/src/leben/tuning.rs):
## build plan, prices and driving values. Without the library every car stays factory-built.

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
	return _parse(ClassDB.class_call_static(NATIVE, &"sanitize", JSON.stringify(raw)))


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


static func _parse(text: Variant) -> Dictionary:
	var data: Variant = JSON.parse_string(str(text))
	return data if data is Dictionary else {}
