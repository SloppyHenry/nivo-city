class_name MapMetro
extends RefCounted
## Subway of a map (key `ubahn`, feature `ubahn`, `docs/tech/MAP_FORMAT.md`): lines, stations and
## tracks. Rust (`MetroMapNative`) reads, checks and drives it; here it is only carried along.

const KEY := "ubahn"
const NATIVE := &"MetroMapNative"
const LISTS: Array[String] = ["linien", "bahnhoefe", "strecken"]


## German error texts for a raw `ubahn` value; [] if fine or absent.
static func check(raw: Variant) -> Array[String]:
	if raw == null:
		return []
	if not raw is Dictionary:
		return ["ubahn: Objekt erwartet"]
	if not ClassDB.class_exists(NATIVE):
		return ["ubahn: Die Rust-Bibliothek fehlt"]
	var out: Array[String] = []
	var metro: RefCounted = ClassDB.instantiate(NATIVE)
	out.assign(metro.call(&"read", JSON.stringify(raw, "", true, true)) as PackedStringArray)
	return out


## Whether [param metro] holds anything.
static func used(metro: Variant) -> bool:
	if not metro is Dictionary:
		return false
	return LISTS.any(
		func(k: String) -> bool:
			var v: Variant = (metro as Dictionary).get(k)
			return v is Array and not (v as Array).is_empty()
	)


## Map data for [param metro]: {} if it holds nothing.
static func stored(metro: Dictionary) -> Dictionary:
	return metro if used(metro) else {}
