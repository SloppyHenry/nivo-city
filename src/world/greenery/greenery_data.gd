class_name GreeneryData
extends RefCounted
## Loading/saving the JSON override file next to the street plan.


static func path_for(plan_path: String) -> String:
	if plan_path.ends_with(".json"):
		return plan_path.substr(0, plan_path.length() - 5) + ".greenery.json"
	return plan_path + ".greenery.json"


static func load_file(path: String) -> Dictionary:
	var empty_a: Array[Dictionary] = []
	var empty_o: Array[Dictionary] = []
	var result := {"areas": empty_a, "objects": empty_o}
	if not FileAccess.file_exists(path):
		return result
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return result
	var text := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return result
	var d: Dictionary = parsed
	var areas: Array[Dictionary] = []
	if d.has("areas") and d["areas"] is Array:
		for entry: Variant in d["areas"]:
			if entry is Dictionary:
				var e: Dictionary = entry
				if _valid_area(e):
					areas.append(e)
	var objects: Array[Dictionary] = []
	if d.has("objects") and d["objects"] is Array:
		for entry: Variant in d["objects"]:
			if entry is Dictionary:
				var e: Dictionary = entry
				if _valid_object(e):
					e["key"] = TreeModels.current(str(e["key"]))
					objects.append(e)
	result["areas"] = areas
	result["objects"] = objects
	return result


static func _valid_area(e: Dictionary) -> bool:
	if not e.has("points"):
		return false
	var pts: Variant = e["points"]
	if not (pts is Array):
		return false
	return (pts as Array).size() >= 2


static func _valid_object(e: Dictionary) -> bool:
	if not e.has("key"):
		return false
	var k := str(e["key"])
	return not k.is_empty()


static func save_file(path: String, areas: Array[Dictionary], objects: Array[Dictionary]) -> bool:
	var data := {"version": 1, "areas": areas, "objects": objects}
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	return true


static func points_of(area: Dictionary) -> PackedVector2Array:
	var result := PackedVector2Array()
	if not area.has("points"):
		return result
	var pts: Variant = area["points"]
	if not (pts is Array):
		return result
	for p: Variant in pts as Array:
		if p is Array and (p as Array).size() >= 2:
			var arr: Array = p
			result.append(Vector2(float(arr[0]), float(arr[1])))
	return result
