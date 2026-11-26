class_name PlacementStore
extends RefCounted
## Platzierungen des Gebäude-Editors (Einträge {key,x,z,rot}) mit Grundrissen
## und Rückgängig-Stapel. Rein; Laden/Speichern über [BuildingOverrides].

var entries: Array[Dictionary] = []
var polys: Array[PackedVector2Array] = []
## Modell-Rechtecke: key -> Rect2 (lokal xz), bei Bedarf über [member _rect_fn] gefüllt.
var rects: Dictionary = {}
var _undo: Array = []
var _rect_fn: Callable


## [rect_fn]: key -> Rect2 (nur für Modelle, die noch nicht in [member rects] stehen).
func _init(rect_fn: Callable) -> void:
	_rect_fn = rect_fn


## Rechteck des Modells [key] (einmal ermittelt, dann gecacht).
func rect_of(key: String) -> Rect2:
	if not rects.has(key):
		rects[key] = _rect_fn.call(key)
	return rects[key]


func load_from(path: String) -> void:
	entries.clear()
	polys.clear()
	_undo.clear()
	for e: Dictionary in BuildingOverrides.load_entries(path):
		if rects.has(e["key"]) or ResourceLoader.exists(BuildingAssets.path(e["key"])):
			_push(e)


func save_to(path: String) -> bool:
	return BuildingOverrides.save_entries(path, entries)


func poly_of(e: Dictionary) -> PackedVector2Array:
	return BuildingSnap.footprint(Vector2(e["x"], e["z"]), float(e["rot"]), rect_of(e["key"]))


## Fügt [list] als einen Rückgängig-Schritt hinzu.
func add(list: Array[Dictionary]) -> void:
	if list.is_empty():
		return
	for e: Dictionary in list:
		_push(e)
	_undo.append({"added": list.size()})


## Entfernt den Eintrag, dessen Grundriss [p] enthält; true, wenn einer weg ist.
func remove_at(p: Vector2) -> bool:
	for i: int in range(entries.size() - 1, -1, -1):
		if Geometry2D.is_point_in_polygon(p, polys[i]):
			_undo.append({"removed": entries[i], "index": i})
			entries.remove_at(i)
			polys.remove_at(i)
			return true
	return false


## Macht den letzten Schritt rückgängig; false, wenn es keinen gibt.
func undo() -> bool:
	if _undo.is_empty():
		return false
	var step: Dictionary = _undo.pop_back()
	if step.has("added"):
		for _i: int in int(step["added"]):
			entries.pop_back()
			polys.pop_back()
	else:
		var i: int = step["index"]
		entries.insert(i, step["removed"])
		polys.insert(i, poly_of(step["removed"]))
	return true


func _push(e: Dictionary) -> void:
	entries.append(e)
	polys.append(poly_of(e))
