class_name MapState
extends RefCounted
## Zustand der bearbeitbaren Kartenteile als Wörterbuch (tiefe Kopie), für den
## [BuildHistory]. Straßen (Knoten, Segmente) seit B3, Gelände (`terrain`, gepackt) seit B5.

## Felder von [MapData], die der Bau-Modus ändert.
const KEYS: Array[String] = [
	"nodes",
	"segments",
	"buildings_placed",
	"buildings_removed",
	"greenery_areas",
	"greenery_objects",
	"props",
	"districts",
	"player_start",
	"terrain",
]


## Tiefe Kopie der bearbeitbaren Felder von [map].
static func capture(map: MapData) -> Dictionary:
	var out := {}
	for k: String in KEYS:
		var v: Variant = map.get(k)
		out[k] = v.duplicate(true)
	return out


## Schreibt [state] zurück in [map]; unbekannte Schlüssel werden ignoriert.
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
