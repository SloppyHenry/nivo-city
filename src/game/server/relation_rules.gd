class_name RelationRules
extends RefCounted
## Thin bridge to the relationships with residents in Rust (`LifeNative.relations_*`,
## native/rust/src/leben/beziehung*.rs). Without the library there are none.

const NATIVE := &"LifeNative"


static func available() -> bool:
	return ClassDB.class_exists(NATIVE) and ClassDB.class_has_method(NATIVE, &"relations_sanitize")


static func _parse(raw: Variant) -> Variant:
	return JSON.parse_string(str(raw))


## The validated section `beziehungen`.
static func sanitize(raw: Dictionary) -> Dictionary:
	if not available():
		return {}
	var out: Variant = _parse(
		ClassDB.class_call_static(NATIVE, &"relations_sanitize", JSON.stringify(raw))
	)
	return out if out is Dictionary else {}


## Changes resident [param key] by [param amount] in [param section]; returns the message of a
## resident who became friendlier ("" if none).
static func change(section: Dictionary, key: String, amount: int, now: int) -> String:
	if not available():
		return ""
	var out: Variant = _parse(
		ClassDB.class_call_static(
			NATIVE, &"relations_change", JSON.stringify(section), key, amount, now
		)
	)
	if not out is Dictionary:
		return ""
	_replace(section, out["beziehungen"])
	return str(out["nachricht"])


## The player got to know [param key]; true if that is new.
static func know(section: Dictionary, key: String, now: int) -> bool:
	if not available():
		return false
	var out: Variant = _parse(
		ClassDB.class_call_static(NATIVE, &"relations_know", JSON.stringify(section), key, now)
	)
	if not out is Dictionary:
		return false
	_replace(section, out["beziehungen"])
	return bool(out["neu"])


## {wert, stufe, wort, kennt} of [param key].
static func state(section: Dictionary, key: String) -> Dictionary:
	if not available():
		return {}
	var out: Variant = _parse(
		ClassDB.class_call_static(NATIVE, &"relations_state", JSON.stringify(section), key)
	)
	return out if out is Dictionary else {}


## {"bew:<id>": value} for the crowd simulation.
static func values(section: Dictionary) -> Dictionary:
	if not available():
		return {}
	var out: Variant = _parse(
		ClassDB.class_call_static(NATIVE, &"relations_values", JSON.stringify(section))
	)
	var res: Dictionary = {}
	if out is Dictionary:
		for key: String in out:
			res[key] = int(out[key])  # JSON only knows floats; the crowd takes whole numbers
	return res


## The known residents as contact entries for the apps.
static func contacts(section: Dictionary) -> Array:
	if not available():
		return []
	var out: Variant = _parse(
		ClassDB.class_call_static(NATIVE, &"relations_contacts", JSON.stringify(section))
	)
	return out if out is Array else []


static func _replace(section: Dictionary, with: Variant) -> void:
	section.clear()
	if with is Dictionary:
		section.merge(with)
