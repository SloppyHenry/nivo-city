class_name PlanRects
extends RefCounted
## Footprints the city is planned with when a model was rebuilt a little smaller or larger.
## A row of houses is filled from one end to the other: a few centimeters on one model move and
## swap every house behind it, and with them the houses people live in. [constant FILE] keeps
## the rectangle such a model had before (Godot local xz: x, z, width, depth).

const FILE := "res://resources/world/plan_rects.json"

static var _rects: Dictionary = {}
static var _loaded := false


static func has(key: String) -> bool:
	return _all().has(key)


## Fixed rectangle of [param key]; empty if there is none.
static func of(key: String) -> Rect2:
	return _all().get(key, Rect2())


static func keys() -> Array:
	return _all().keys()


static func _all() -> Dictionary:
	if not _loaded:
		_loaded = true
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
		if raw is Dictionary:
			for key: String in raw:
				var r: Array = raw[key]
				_rects[key] = Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3]))
	return _rects
