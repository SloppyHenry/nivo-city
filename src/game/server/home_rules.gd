class_name HomeRules
extends RefCounted
## Thin bridge to apartment furnishing rules in Rust (`HomeNative`).

const NATIVE := &"HomeNative"
const DEFAULT_TYPE := "innen/wohnen/einzimmer"

static var _catalog_cache: Dictionary = {}


static func available() -> bool:
	return ClassDB.class_exists(NATIVE)


static func sanitize(raw: Dictionary) -> Dictionary:
	if not available():
		return raw.duplicate(true)
	return _parse(ClassDB.class_call_static(NATIVE, &"sanitize", JSON.stringify(raw)))


## Full furniture, surface and color catalog `{moebel, oberflaechen, farben}`.
static func catalog() -> Dictionary:
	if not _catalog_cache.is_empty():
		return _catalog_cache
	if not available():
		return {"moebel": [], "oberflaechen": [], "farben": ["standard"]}
	_catalog_cache = _parse(ClassDB.class_call_static(NATIVE, &"catalog"))
	return _catalog_cache


## Ensures [param owner] has a starter Spilunke; returns `{wohnungen, stand}`.
static func ensure(homes: Dictionary, owner: String, typ: String = DEFAULT_TYPE) -> Dictionary:
	if not available():
		return {"wohnungen": homes, "stand": {}}
	var raw := JSON.stringify(homes)
	return _parse(ClassDB.class_call_static(NATIVE, &"ensure", raw, owner, typ))


## Current apartment state of [param owner] (without mutating [param homes]).
static func view(homes: Dictionary, owner: String, typ: String = DEFAULT_TYPE) -> Dictionary:
	if not available():
		return {}
	return _parse(ClassDB.class_call_static(NATIVE, &"view", JSON.stringify(homes), owner, typ))


## Applies [param action] to [param owner]'s home; returns `{wohnungen, stand, kosten, erstattung, fehler}`.
static func apply(
	homes: Dictionary, owner: String, typ: String, action: Dictionary, cash: int
) -> Dictionary:
	if not available():
		return {"fehler": "Auf diesem Server nicht verfügbar"}
	var raw := JSON.stringify(homes)
	var act := JSON.stringify(action)
	return _parse(ClassDB.class_call_static(NATIVE, &"apply", raw, owner, typ, act, cash))


## Tries [param actions] one after another on a copy of [param stand] with [param cash]
## (the editor's preview; nothing changes): `{fehler, kosten, erstattung}`.
static func check(stand: Dictionary, actions: Array, cash: int) -> Dictionary:
	if not available() or not ClassDB.class_has_method(NATIVE, &"check"):
		return {"fehler": "", "kosten": 0, "erstattung": 0}
	var raw := JSON.stringify(stand)
	return _parse(ClassDB.class_call_static(NATIVE, &"check", raw, JSON.stringify(actions), cash))


## [param stand] with names, sizes, room and surfaces for the phone app.
static func for_phone(stand: Dictionary) -> Dictionary:
	if not available():
		return stand.duplicate(true)
	return _parse(ClassDB.class_call_static(NATIVE, &"for_phone", JSON.stringify(stand)))


static func _parse(text: String) -> Dictionary:
	var data: Variant = JSON.parse_string(text)
	return data if data is Dictionary else {}
