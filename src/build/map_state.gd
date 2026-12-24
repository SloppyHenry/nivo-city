class_name MapState
extends RefCounted
## State of the editable map parts as a dictionary (deep copy), for
## [BuildHistory]: streets (nodes, segments) and terrain (`terrain`, packed).

## Fields of [MapData] that the build mode changes.
const KEYS: Array[String] = [
	"nodes",
	"segments",
	"plazas",
	"buildings_placed",
	"buildings_removed",
	"greenery_areas",
	"greenery_objects",
	"props",
	"stops",
	"districts",
	"player_start",
	"zones",
	"places",
	"starts",
	"terrain",
	"environment",
	"edge",
	"metro",
]


## Deep copy of the editable fields of [map].
static func capture(map: MapData) -> Dictionary:
	var out := {}
	for k: String in KEYS:
		var v: Variant = map.get(k)
		out[k] = v.duplicate(true)
	return out


## Writes [state] back into [map]; unknown keys are ignored.
static func restore(map: MapData, state: Dictionary) -> void:
	for k: String in KEYS:
		if not state.has(k):
			continue
		var v: Variant = state[k].duplicate(true)
		match typeof(v):
			TYPE_ARRAY:
				(map.get(k) as Array).assign(v)
			TYPE_DICTIONARY:
				map.set(k, v)
