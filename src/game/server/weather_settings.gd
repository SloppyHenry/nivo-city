class_name WeatherSettings
extends RefCounted
## The server's weather settings (section `uhr.wetter`): season, allowed
## situations, frequency of bad weather, seed and an optional manual situation.
## The weather itself is computed in Rust ([code]WeatherNative[/code]) from these
## settings and the game clock, the same on server and clients. Pure data.

const NATIVE := &"WeatherNative"
const SEASONS: PackedStringArray = ["fruehling", "sommer", "herbst", "winter"]
## Situations in display order (same names as in Rust).
const SITUATIONS: PackedStringArray = [
	"klar",
	"leicht_bewoelkt",
	"bedeckt",
	"nebel",
	"niesel",
	"regen",
	"sturm",
	"gewitter",
	"schnee",
	"schneesturm",
]
const MAX_FREQUENCY := 3.0


## Healthy default: all situations of the season, normal frequency, winter.
static func preset() -> Dictionary:
	if ClassDB.class_exists(NATIVE):
		return ClassDB.class_call_static(NATIVE, &"preset")
	return {
		"jahreszeit": "winter",
		"erlaubt": Array(SITUATIONS),
		"haeufigkeit": 1.0,
		"seed": 1,
	}


## Validated settings from [param raw]; missing or wrong keys keep the preset.
static func sanitize(raw: Variant) -> Dictionary:
	var out := preset()
	if not raw is Dictionary:
		return out
	var d: Dictionary = raw
	if _named(d.get("jahreszeit"), SEASONS):
		out["jahreszeit"] = d["jahreszeit"]
	if d.get("erlaubt") is Array:
		var allowed: Array = []
		for name: Variant in d["erlaubt"]:
			if _named(name, SITUATIONS) and not name in allowed:
				allowed.append(name)
		out["erlaubt"] = allowed
	if d.get("haeufigkeit") is float or d.get("haeufigkeit") is int:
		out["haeufigkeit"] = clampf(float(d["haeufigkeit"]), 0.0, MAX_FREQUENCY)
	if d.get("seed") is int or d.get("seed") is float:
		out["seed"] = int(d["seed"]) & 0x7fffffff
	var manual := _manual(d.get("manuell"))
	if not manual.is_empty():
		out["manuell"] = manual
	return out


static func _named(value: Variant, names: PackedStringArray) -> bool:
	return value is String and names.has(value)


## {lage, ab, bis} with bis = -1 for "until revoked"; {} if invalid.
static func _manual(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return {}
	var d: Dictionary = raw
	var start: Variant = d.get("ab")
	if not _named(d.get("lage"), SITUATIONS) or not (start is float or start is int):
		return {}
	var end: Variant = d.get("bis", -1.0)
	var until := float(end) if end is float or end is int else -1.0
	return {"lage": d["lage"], "ab": maxf(float(start), 0.0), "bis": until}


## Weather values at [param seconds]: lage, wolken, regen, schnee, wind, nebel,
## blitze, naesse, schneedecke. Without the library: clear and dry.
static func sample(seconds: float, settings: Dictionary) -> Dictionary:
	if ClassDB.class_exists(NATIVE):
		return ClassDB.class_call_static(NATIVE, &"sample", seconds, settings)
	return {
		"lage": "klar",
		"wolken": 0.05,
		"regen": 0.0,
		"schnee": 0.0,
		"wind": 0.1,
		"nebel": 0.0,
		"blitze": 0.0,
		"naesse": 0.0,
		"schneedecke": 0.0,
	}


## Lightning strikes after second [param from] up to [param to] for a listener at [param ear]
## (x, z): ort, staerke, entfernung (m), verzoegerung (s), helligkeit, keim. The same for all
## players; without the library there are none.
static func strikes(from: float, to: float, settings: Dictionary, ear: Vector2) -> Array:
	if not ClassDB.class_exists(NATIVE):
		return []
	return ClassDB.class_call_static(NATIVE, &"strikes", from, to, settings, ear)
