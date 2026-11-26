class_name GreeneryStore
extends RefCounted
## Speicher für Bepflanzungs-Flächen und Einzelobjekte mit Rückgängig-Stapel.

var areas: Array[Dictionary] = []
var objects: Array[Dictionary] = []
var _undo: Array[Dictionary] = []


func load_from(path: String) -> void:
	var data := GreeneryData.load_file(path)
	areas.clear()
	objects.clear()
	_undo.clear()
	for area: Dictionary in data["areas"]:
		areas.append(_deep_dict(area))
	for obj: Dictionary in data["objects"]:
		objects.append(_deep_dict(obj))


func save_to(path: String) -> bool:
	return GreeneryData.save_file(path, areas, objects)


func add_object(obj: Dictionary) -> void:
	_push_undo()
	objects.append(_deep_dict(obj))


## Mehrere Objekte als ein Rückgängig-Schritt.
func add_objects(list: Array[Dictionary]) -> void:
	_push_undo()
	for obj: Dictionary in list:
		objects.append(_deep_dict(obj))


func add_area(area: Dictionary) -> void:
	_push_undo()
	areas.append(_deep_dict(area))


func remove_near(p: Vector2) -> bool:
	var nearest_obj := -1
	var nearest_dist := 2.0
	for i: int in objects.size():
		var o: Dictionary = objects[i]
		var op := Vector2(float(o.get("x", 0.0)), float(o.get("z", 0.0)))
		var d := op.distance_to(p)
		if d <= nearest_dist:
			nearest_dist = d
			nearest_obj = i
	if nearest_obj >= 0:
		_push_undo()
		objects.remove_at(nearest_obj)
		return true
	var area_idx := -1
	var best := 1.0e9
	for i: int in areas.size():
		var area: Dictionary = areas[i]
		var pts := GreeneryData.points_of(area)
		var shape := str(area.get("shape", "polygon"))
		var d := 1.0e9
		if shape == "line":
			for j: int in pts.size() - 1:
				var c := Geometry2D.get_closest_point_to_segment(p, pts[j], pts[j + 1])
				d = minf(d, p.distance_to(c))
		else:
			if Geometry2D.is_point_in_polygon(p, pts):
				d = 0.0
			else:
				for j: int in pts.size():
					var a := pts[j]
					var b := pts[(j + 1) % pts.size()]
					var c := Geometry2D.get_closest_point_to_segment(p, a, b)
					d = minf(d, p.distance_to(c))
		if d < best:
			best = d
			area_idx = i
	if area_idx >= 0:
		var area: Dictionary = areas[area_idx]
		var shape := str(area.get("shape", "polygon"))
		var pts := GreeneryData.points_of(area)
		var ok := false
		if shape == "line":
			ok = best < 3.0
		else:
			ok = Geometry2D.is_point_in_polygon(p, pts) or best < 0.001
		if ok:
			_push_undo()
			areas.remove_at(area_idx)
			return true
	return false


func undo() -> bool:
	if _undo.is_empty():
		return false
	var snap: Dictionary = _undo.pop_back()
	areas.clear()
	objects.clear()
	for a: Variant in snap["areas"]:
		areas.append(_deep_dict(a as Dictionary))
	for o: Variant in snap["objects"]:
		objects.append(_deep_dict(o as Dictionary))
	return true


func _push_undo() -> void:
	var snap := {"areas": _deep_array(areas), "objects": _deep_array(objects)}
	_undo.append(snap)


func _deep_array(src: Array[Dictionary]) -> Array:
	var out: Array = []
	for item: Dictionary in src:
		out.append(_deep_dict(item))
	return out


func _deep_dict(src: Dictionary) -> Dictionary:
	return src.duplicate(true)
