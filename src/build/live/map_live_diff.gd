class_name MapLiveDiff
extends RefCounted
## What one change of the AI did, for the panel, the highlights and the camera: counts in
## words, the places of new things and the houses that appear one by one. Pure.

## Field of [MapState] → [one, many].
const NAMES := {
	"segments": ["Straße", "Straßen"],
	"plazas": ["Kreisverkehr/Platz", "Kreisverkehre/Plätze"],
	"buildings_placed": ["Haus", "Häuser"],
	"greenery_objects": ["Objekt", "Objekte"],
	"greenery_areas": ["Grünfläche", "Grünflächen"],
	"stops": ["Haltepunkt", "Haltepunkte"],
	"zones": ["Bezirk", "Bezirke"],
	"places": ["Ort", "Orte"],
	"starts": ["Start", "Starts"],
	"props": ["Einzelobjekt", "Einzelobjekte"],
}
## Fields without a list: only named.
const WHOLE := {
	"terrain": "Gelände",
	"player_start": "Spielerstart",
	"environment": "Zeit und Wetter",
	"edge": "Kartenrand",
}


## {"text", "spots": Array[Vector2], "houses": Array[Dictionary], "box": Rect2}.
static func compare(before: Dictionary, after: Dictionary) -> Dictionary:
	var parts: PackedStringArray = []
	var spots: Array[Vector2] = []
	var houses: Array[Dictionary] = []
	var index := {}
	for n: Dictionary in after.get("nodes", []):
		index[int(n["id"])] = Vector2(float(n["x"]), float(n["z"]))
	for field: String in NAMES:
		var fresh := _missing(after.get(field, []), before.get(field, []))
		var gone := _missing(before.get(field, []), after.get(field, []))
		var words: Array = NAMES[field]
		if not fresh.is_empty():
			parts.append("+%d %s" % [fresh.size(), words[0 if fresh.size() == 1 else 1]])
		if not gone.is_empty():
			parts.append("−%d %s" % [gone.size(), words[0 if gone.size() == 1 else 1]])
		for e: Dictionary in fresh:
			spots.append_array(_spots(e, index))
		if field == "buildings_placed":
			houses.assign(fresh)
	for field: String in WHOLE:
		if before.get(field) != after.get(field):
			parts.append(str(WHOLE[field]))
	return {"text": ", ".join(parts), "spots": spots, "houses": houses, "box": _box(spots)}


## Entries of [param a] that are not in [param b].
static func _missing(a: Array, b: Array) -> Array:
	var known := {}
	for e: Dictionary in b:
		known[e.hash()] = true
	return a.filter(func(e: Dictionary) -> bool: return not known.has(e.hash()))


static func _spots(e: Dictionary, index: Dictionary) -> Array[Vector2]:
	if e.has("a") and e.has("b"):
		var line := MapGeometry.polyline(e, index)
		return [] if line.is_empty() else [line[0], line[-1]] as Array[Vector2]
	if e.has("x") and e.has("z"):
		return [Vector2(float(e["x"]), float(e["z"]))]
	for key: String in ["polygon", "punkte"]:
		if e.get(key) is Array and not (e[key] as Array).is_empty():
			var sum := Vector2.ZERO
			for p: Array in e[key]:
				sum += Vector2(float(p[0]), float(p[1]))
			return [sum / float((e[key] as Array).size())]
	return []


static func _box(spots: Array[Vector2]) -> Rect2:
	if spots.is_empty():
		return Rect2()
	var box := Rect2(spots[0], Vector2.ZERO)
	for p: Vector2 in spots:
		box = box.expand(p)
	return box
