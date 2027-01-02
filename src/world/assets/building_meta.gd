class_name BuildingMeta
extends RefCounted
## What the city planning needs of every model, without its meshes: bounding box of the
## near stage, footprint, top attachment, entrances and whether it carries its own shop
## lettering. Written once from the GLBs by `tools/dev/building_meta.gd` into [constant
## FILE]. The dedicated server ships without most models (small package) and plans the
## same city as the players from this file; [BuildingAssets] falls back to it whenever a
## GLB is missing. `test_building_meta.gd` checks that the file matches the GLBs.

const FILE := "res://resources/world/building_meta.json"
const VERSION := 1

## Field of a large model: what it has on the ground ([BuildingOutline]).
const PARTS := "parts"

static var _models: Dictionary = {}
static var _loaded := false


## Whether the file knows [param key] ("group/model").
static func has(key: String) -> bool:
	return _all().has(key)


## Entry for [BuildingAssets] (aabb, foot, anchor, entrances; no meshes); empty if unknown.
static func entry(key: String) -> Dictionary:
	var m: Dictionary = _all().get(key, {})
	if m.is_empty():
		return {}
	return decode(m)


## All known model keys.
static func keys() -> Array:
	return _all().keys()


## Whether [param key] carries its own lettering; false if unknown.
static func lettering(key: String) -> bool:
	ModelUse.note(key)
	return bool((_all().get(key, {}) as Dictionary).get("schrift", false))


## The stored record of [param key] as it is; {} if unknown ([BuildingPlaces] reads its part).
static func record_of(key: String) -> Dictionary:
	ModelUse.note(key)
	return _all().get(key, {})


## Like [method record_of], without counting as a use ([ModelUse]).
static func stored(key: String) -> Dictionary:
	return _all().get(key, {})


## JSON-safe record of one model.
static func encode(
	box: AABB, foot: PackedVector2Array, anchor: Variant, doors: Array, sign: bool
) -> Dictionary:
	var pts: Array = []
	for p: Vector2 in foot:
		pts.append([p.x, p.y])
	var ents: Array = []
	for e: Dictionary in doors:
		var pos: Vector3 = e["pos"]
		var dir: Vector2 = e["dir"]
		var rec := {"art": e["art"], "pos": [pos.x, pos.y, pos.z], "width": e["width"]}
		rec.merge({"dir": [dir.x, dir.y], "doors": Array(e["doors"] as PackedStringArray)})
		ents.append(rec)
	var top: Variant = null
	if anchor is Vector3:
		top = [anchor.x, anchor.y, anchor.z]
	var b := [box.position.x, box.position.y, box.position.z, box.size.x, box.size.y, box.size.z]
	return {"aabb": b, "foot": pts, "anchor": top, "entrances": ents, "schrift": sign}


## Back from [method encode] into the shapes [BuildingAssets] uses.
static func decode(m: Dictionary) -> Dictionary:
	var b: Array = m["aabb"]
	var foot := PackedVector2Array()
	for p: Array in m["foot"]:
		foot.append(Vector2(float(p[0]), float(p[1])))
	var ents: Array[Dictionary] = []
	for e: Dictionary in m["entrances"]:
		var pos: Array = e["pos"]
		var dir: Array = e["dir"]
		var rec := {"art": str(e["art"]), "width": float(e["width"])}
		rec["pos"] = Vector3(float(pos[0]), float(pos[1]), float(pos[2]))
		rec["dir"] = Vector2(float(dir[0]), float(dir[1]))
		rec["doors"] = PackedStringArray(e["doors"])
		ents.append(rec)
	var anchor: Variant = null
	if m["anchor"] is Array:
		var a: Array = m["anchor"]
		anchor = Vector3(float(a[0]), float(a[1]), float(a[2]))
	return {
		"aabb": AABB(Vector3(b[0], b[1], b[2]), Vector3(b[3], b[4], b[5])),
		"foot": foot,
		"anchor": anchor,
		"entrances": ents,
	}


## Writes [param models] (key -> [method encode]) to [constant FILE]; false on error.
static func write(models: Dictionary) -> bool:
	var f := FileAccess.open(FILE, FileAccess.WRITE)
	if f == null:
		return false
	var keys := models.keys()
	keys.sort()
	var sorted := {}
	for k: String in keys:
		sorted[k] = models[k]
	f.store_string(JSON.stringify({"version": VERSION, "models": sorted}, "\t", false, true))
	f.close()
	_loaded = false
	return true


static func _all() -> Dictionary:
	if not _loaded:
		_loaded = true
		_models = {}
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
		if raw is Dictionary and int((raw as Dictionary).get("version", 0)) == VERSION:
			_models = (raw as Dictionary).get("models", {})
	return _models
