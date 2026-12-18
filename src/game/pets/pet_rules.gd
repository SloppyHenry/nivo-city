class_name PetRules
extends RefCounted
## Thin bridge to the pet rules in Rust (`PetNative`, native/rust/src/leben/haustier*.rs):
## kinds, owned pets, needs and actions. Without the library there are no pets.

const NATIVE := &"PetNative"
const UNAVAILABLE_TEXT := "Haustiere gibt es auf diesem Server nicht"
## Actions a client may ask for ([PetMessage]).
const ACTIONS: Array[String] = [
	"adoptieren", "umbenennen", "abgeben", "mitnehmen", "dalassen", "streicheln", "fuettern"
]
## Mood shown per `laune`.
const MOODS: Dictionary = {
	"froh": "glücklich",
	"zufrieden": "zufrieden",
	"hungrig": "hungrig",
	"traurig": "traurig",
}


static func available() -> bool:
	return ClassDB.class_exists(NATIVE)


## All kinds ({id, name, preis, groesse, tempo, mitnahme, wohnung, eigenheit, laut, felle}).
static func kinds() -> Array:
	if not available():
		return []
	var data: Variant = JSON.parse_string(str(ClassDB.class_call_static(NATIVE, &"kinds")))
	return data if data is Array else []


## The kind [param id]; {} if unknown.
static func kind(id: String) -> Dictionary:
	for k: Variant in kinds():
		if k is Dictionary and str((k as Dictionary).get("id", "")) == id:
			return k
	return {}


## Validated section `tiere`; {} without the library or without pets.
static func sanitize(raw: Variant, now: int = LifeRules.unix_now()) -> Dictionary:
	if not raw is Dictionary or not available():
		return {}
	return _parse(ClassDB.class_call_static(NATIVE, &"sanitize", JSON.stringify(raw), now))


## Pets with settled needs and mood, for the owner's screens: {liste, max}.
static func view(raw: Dictionary, now: int = LifeRules.unix_now()) -> Dictionary:
	if not available():
		return {"liste": [], "max": 0}
	return _parse(ClassDB.class_call_static(NATIVE, &"view", JSON.stringify(raw), now))


## The pet along as others see it {art, fell, name}; {} without one.
static func shown(raw: Dictionary, now: int = LifeRules.unix_now()) -> Dictionary:
	if not available() or raw.is_empty():
		return {}
	return _parse(ClassDB.class_call_static(NATIVE, &"shown", JSON.stringify(raw), now))


## The pets for the phone app: settled needs with `zeit`, rates and possible actions.
static func phone(pets: Dictionary, life: Dictionary, now: int) -> Dictionary:
	if not available():
		return {"zeit": now, "liste": [], "max": 0, "vorrat": {}}
	var text: Variant = ClassDB.class_call_static(
		NATIVE, &"phone", JSON.stringify(pets), JSON.stringify(life), now
	)
	return _parse(text)


## Runs [param action]; {tiere, leben?, kosten, fehler, gezeigt} or {} without the library.
static func act(
	pets: Dictionary, life: Dictionary, action: String, id: String, wish: Dictionary, now: int
) -> Dictionary:
	if not available():
		return {}
	var raw := JSON.stringify(pets)
	var text: Variant = ClassDB.class_call_static(
		NATIVE, &"act", raw, JSON.stringify(life), action, id, JSON.stringify(wish), now
	)
	return _parse(text)


static func _parse(text: Variant) -> Dictionary:
	var data: Variant = JSON.parse_string(str(text))
	return data if data is Dictionary else {}
