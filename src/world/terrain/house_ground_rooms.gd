class_name HouseGroundRooms
extends RefCounted
## Keeps the drawn terrain out of the rooms on the ground floor of the houses one can enter: a
## house stands on the lowest point of its ground, uphill the terrain lies above its floor. The
## heights of the terrain stay as they are. What is cut is decided in Rust
## ([code]MeshCutNative.rooms[/code]).

const NATIVE := &"MeshCutNative"
## Key of the rooms in [BuildingMeta].
const META := "zimmer"
## The opening ends this far inside the walls around a room (m).
const IN_WALL := 0.13
## Rooms on the ground itself: the way to the yard.
const PASSAGE := "durchfahrt"
## Half the size of the largest house (m).
const REACH := 80.0

static var _rooms: Dictionary[String, PackedFloat32Array] = {}
static var _catalog: InteriorCatalog = null

var _cells: HouseCells = null
## Places (xz) of changed houses whose ground is still to be drawn anew.
var _changed: Array[Rect2] = []


## Follows the houses of [param cells].
func watch(cells: HouseCells) -> void:
	_cells = cells
	cells.house_changed.connect(_on_changed)


func is_settled() -> bool:
	return _changed.is_empty()


## Tiles of [param field] whose houses changed since the last call.
func outdated(field: HeightField) -> Array[Vector2i]:
	var found := {}
	for box: Rect2 in _changed:
		for t: Vector2i in field.tiles_in(box):
			found[t] = true
	_changed.clear()
	var out: Array[Vector2i] = []
	out.assign(found.keys())
	return out


## The rooms in [param box] as [outlines (four corners in xz each), heights of the floors].
func in_box(box: Rect2) -> Array:
	var outlines := PackedVector2Array()
	var floors := PackedFloat32Array()
	if _cells == null:
		return [outlines, floors]
	var half := maxf(box.size.x, box.size.y) * 0.5 + REACH
	for p: GlbPlacement in _cells.houses_near(box.get_center(), half):
		var all := rooms_of(p.group + "/" + p.model)
		for i: int in range(0, all.size(), 5):
			var rect := Rect2(all[i], all[i + 1], all[i + 2] - all[i], all[i + 3] - all[i + 1])
			var outline := BuildingOverrides.footprint_of(p.transform, rect)
			if _bounds(outline).intersects(box):
				outlines.append_array(outline)
				floors.append(p.transform.origin.y + all[i + 4])
	return [outlines, floors]


## The terrain [param arrays] without the [param rooms] ([method in_box]) it reaches into.
static func cut(arrays: Array, rooms: Array) -> Array:
	if rooms.is_empty() or (rooms[1] as PackedFloat32Array).is_empty():
		return arrays
	if not ClassDB.class_has_method(NATIVE, &"rooms"):
		return arrays
	return ClassDB.class_call_static(NATIVE, &"rooms", arrays, rooms[0], rooms[1])


## Rooms on the ground floor of the model [param key]: x0, z0, x1, z1, floor each.
static func rooms_of(key: String) -> PackedFloat32Array:
	if not _rooms.has(key):
		var text := str(BuildingMeta.stored(key).get(META, ""))
		var all := PackedStringArray() if text.is_empty() else text.split(" ")
		_rooms[key] = PackedFloat32Array(Array(all))
	return _rooms[key]


## [method rooms_of] as [BuildingMeta] keeps it, read from the [param nodes] of its file; empty
## for houses nobody enters.
static func record(key: String, nodes: Array) -> String:
	if nodes.is_empty():
		return str(BuildingMeta.stored(key).get(META, ""))
	if _catalog == null:
		_catalog = InteriorCatalog.load_file()
	if not _catalog.has(key):
		return ""
	var out := PackedStringArray()
	for n: Dictionary in nodes:
		var extras: Variant = n.get("extras")
		if extras is Dictionary and (extras as Dictionary).has("raeume"):
			for v: float in _ground_floor(extras as Dictionary):
				out.append(str(snappedf(v, 0.001)))
			break
	return " ".join(out)


static func _ground_floor(extras: Dictionary) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var list: Variant = extras["raeume"]
	if list is String:
		list = JSON.parse_string(list as String)
	if not list is Array:
		return out
	for r: Dictionary in InteriorRooms.lifted(list as Array, extras):
		var inside: bool = r.has("x") and r.has("y") and r.has("boden_z")
		if not inside or int(r.get("etage", 0)) != 0:
			continue
		if bool(r.get("offen", false)) or str(r.get("typ", "")) == PASSAGE:
			continue
		var x: Array = r["x"]
		var y: Array = r["y"]  # towards the street, z points the other way
		out.append_array([float(x[0]) - IN_WALL, -float(y[1]) - IN_WALL])
		out.append_array([float(x[1]) + IN_WALL, -float(y[0]) + IN_WALL, float(r["boden_z"])])
	return out


func _on_changed(p: GlbPlacement) -> void:
	if rooms_of(p.group + "/" + p.model).is_empty():
		return
	var at := Vector2(p.transform.origin.x, p.transform.origin.z)
	_changed.append(Rect2(at, Vector2.ZERO).grow(1.0))
	for c: Vector2 in p.footprint:
		_changed[-1] = _changed[-1].expand(c)


static func _bounds(outline: PackedVector2Array) -> Rect2:
	var out := Rect2(outline[0], Vector2.ZERO)
	for c: Vector2 in outline:
		out = out.expand(c)
	return out
