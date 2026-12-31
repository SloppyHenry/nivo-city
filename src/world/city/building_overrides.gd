class_name BuildingOverrides
extends RefCounted
## Hand-placed buildings from the building editor: saving/loading as JSON and
## applying them to automatically planned buildings (handwork takes precedence).

## File extension of the building override file.
const FILE_SUFFIX := ".buildings.json"
## Maximum center distance for a removal entry to hit a building (m).
const REMOVE_TOL := 1.0


## Path of the override file for a plan path.
static func path_for(plan_path: String) -> String:
	return plan_path.get_basename() + FILE_SUFFIX


## Loads the entries from [path]; a missing file gives an empty array.
static func load_entries(path: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not FileAccess.file_exists(path):
		return out
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("BuildingOverrides: Datei nicht lesbar: %s" % path)
		return out
	var text := f.get_as_text()
	f.close()
	var raw: Variant = JSON.parse_string(text)
	if not raw is Dictionary:
		push_error("BuildingOverrides: kein JSON-Objekt in %s" % path)
		return out
	var placements: Variant = (raw as Dictionary).get("placements", [])
	if not placements is Array:
		return out
	for item: Variant in placements:
		if not item is Dictionary:
			continue
		var d: Dictionary = item as Dictionary
		var key := str(d.get("key", "")).strip_edges()
		if key.is_empty():
			continue
		var entry: Dictionary = {
			"key": key,
			"x": float(d.get("x", 0.0)),
			"z": float(d.get("z", 0.0)),
			"rot": float(d.get("rot", 0.0)),
		}
		out.append(entry)
	return out


## Removed generator buildings: centers of their footprints (list `removed` in the file).
static func load_removed(path: String) -> Array[Vector2]:
	var out: Array[Vector2] = []
	if not FileAccess.file_exists(path):
		return out
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not raw is Dictionary:
		return out
	var removed: Variant = (raw as Dictionary).get("removed", [])
	if not removed is Array:
		return out
	for item: Variant in removed:
		if item is Dictionary:
			var d: Dictionary = item as Dictionary
			out.append(Vector2(float(d.get("x", 0.0)), float(d.get("z", 0.0))))
	return out


## Center of a footprint.
static func centroid_of(poly: PackedVector2Array) -> Vector2:
	var sum := Vector2.ZERO
	for p: Vector2 in poly:
		sum += p
	return sum / maxf(1.0, float(poly.size()))


## Does footprint [poly] belong to a removed building (center accurate to 1 m)?
static func is_removed(poly: PackedVector2Array, removed: Array[Vector2]) -> bool:
	if poly.is_empty():
		return false
	var c := centroid_of(poly)
	for r: Vector2 in removed:
		if c.distance_to(r) <= REMOVE_TOL:
			return true
	return false


## Writes [entries] (and the list [removed] as {x, z}) to [path]; true on success.
static func save_entries(
	path: String, entries: Array[Dictionary], removed: Array[Dictionary] = []
) -> bool:
	var data: Dictionary = {"version": 1, "placements": entries}
	if not removed.is_empty():
		data["removed"] = removed
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data, "  "))
	f.close()
	return true


## Transform from an entry; y height optional.
static func transform_of(entry: Dictionary, y: float = 0.0) -> Transform3D:
	var x := float(entry.get("x", 0.0))
	var z := float(entry.get("z", 0.0))
	var rot := float(entry.get("rot", 0.0))
	var basis := Basis(Vector3.UP, deg_to_rad(rot))
	return Transform3D(basis, Vector3(x, y, z))


## The four corners of the local xz rectangle [rect] in world xz.
static func footprint_of(xf: Transform3D, rect: Rect2) -> PackedVector2Array:
	var pos := rect.position
	var end := rect.end
	var corners: Array[Vector2] = [
		Vector2(pos.x, pos.y),
		Vector2(end.x, pos.y),
		Vector2(end.x, end.y),
		Vector2(pos.x, end.y),
	]
	var out := PackedVector2Array()
	for c: Vector2 in corners:
		var w := xf * Vector3(c.x, 0.0, c.y)
		out.append(Vector2(w.x, w.z))
	return out


## Changes to the shop of [param entry]; empty = its standard.
static func shop_of(entry: Dictionary) -> Dictionary:
	var changes: Variant = entry.get(HouseKind.FIELD, {})
	return changes if changes is Dictionary else {}


## Map entry for model [param key] where [param p] stands.
static func entry_at(p: GlbPlacement, key: String) -> Dictionary:
	var o := p.transform.origin
	var rot := fposmod(rad_to_deg(p.transform.basis.get_euler().y), 360.0)
	return {
		"key": key,
		"x": snappedf(o.x, 0.01),
		"z": snappedf(o.z, 0.01),
		"rot": snappedf(rot, 0.01),
	}


## Builds a [GlbPlacement] from an entry.
static func to_placement(entry: Dictionary, rect: Rect2) -> GlbPlacement:
	var p := GlbPlacement.new()
	var key := str(entry.get("key", ""))
	p.group = key.get_slice("/", 0)
	p.model = key.get_slice("/", 1)
	p.transform = transform_of(entry, YardModels.lift(key))
	p.footprint = footprint_of(p.transform, rect)
	p.area_name = "HANDARBEIT"
	p.shop = shop_of(entry)
	if p.group == IslandPlanner.GROUP or key.begins_with(RideModel.GROUP):
		_shape_island(p, key)
	return p


## Broadway houses are slanted and the plaza of the wheel reaches over a canal: their true ground
## plan instead of the rectangle around it, which would push out the neighbours. Broadway houses
## also get the top attachment the planner gives them.
static func _shape_island(p: GlbPlacement, key: String) -> void:
	if not BuildingAssets.exists(key):
		return
	var foot := BuildingAssets.footprint(key)
	if not foot.is_empty():
		p.footprint = GlbPlacement.polygon_to_world(p.transform, foot)
	var anchor: Variant = BuildingAssets.anchor(key)
	if anchor == null:
		return
	var at := p.transform.origin
	var count := IslandPlanner.ADDONS.size()
	p.addon = IslandPlanner.ADDONS[posmod(roundi(at.x) + roundi(at.z), count)]
	if IslandPlanner.is_mirrored(p.model):
		p.addon += IslandPlanner.MIRROR_SUFFIX
	p.addon_offset = anchor


## Applies manual placements to the automatic ones: overlapping
## automatic ones are dropped, manual ones are appended. [removed] = generator
## buildings removed in the editor (centers); they are dropped as well.
static func apply(
	auto: Array[GlbPlacement], manual: Array[GlbPlacement], removed: Array[Vector2] = []
) -> Array[GlbPlacement]:
	var manual_footprints: Array[PackedVector2Array] = []
	for m: GlbPlacement in manual:
		manual_footprints.append(m.footprint)
		var key := m.group + "/" + m.model
		if NightlifeModels.TERRACE_M.has(key):  # its terrace stays free as well
			manual_footprints.append(footprint_of(m.transform, NightlifeModels.lot(key)))
	var out: Array[GlbPlacement] = []
	for a: GlbPlacement in auto:
		if is_removed(a.footprint, removed):
			continue
		if not a.footprint.is_empty() and GlbPlacement.overlaps(a.footprint, manual_footprints):
			continue
		out.append(a)
	for m: GlbPlacement in manual:
		out.append(m)
	return out
