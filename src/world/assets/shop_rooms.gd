class_name ShopRooms
extends RefCounted
## The room of a shop at street level: behind its panes the building shader shows shelves with
## goods, or tables and a bar where guests sit ([method HouseKind.of], `raeume` of the model),
## instead of the curtains of the flats. The panes of all other rooms stay as they are.

## Rooms at street level that customers enter.
const PUBLIC: PackedStringArray = ["laden", "verkauf", "diner", "lounge", "saal"]
## From the inside of a room through its wall to the pane (m).
const WALL := 0.9
## So far a pane may reach past the end of its room (m).
const BESIDE := 0.2
const ROOMS := &"raeume"
## Extra of models whose panes all belong to the shop.
const FURNISHED := "laden_json"
const EVERYWHERE := Rect2(-1000.0, -1000.0, 2000.0, 2000.0)

static var _guests: Dictionary[String, bool] = {}


## Ground rectangles (Godot local xz) whose panes at street level belong to the shop of model
## [param key] with the GLB root [param root]; empty for houses without a shop.
static func of(key: String, root: Node) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var extras := GlbMeta.extras(root)
	if HouseKind.is_shop(key) and extras.has(ROOMS):
		var list: Variant = GlbMeta.json_extra(root, ROOMS)
		for r: Dictionary in list if list is Array else []:
			if int(r["etage"]) == 0 and PUBLIC.has(str(r["typ"])):
				out.append(_ground(r["x"], r["y"]).grow(WALL))
	if out.is_empty() and extras.has(FURNISHED):
		out.append(EVERYWHERE)
	return out


## Whether people sit in the shop of [param key] (bar, restaurant) instead of buying goods.
static func has_guests(key: String) -> bool:
	if not _guests.has(key):
		var business := str(HouseKind.shop_of_model(key, {}).get("geschaeft", ""))
		var known: Dictionary = HouseKind.businesses().get(business, {})
		_guests[key] = bool(known.get("gaeste", false))
	return _guests[key]


## Whether a pane at [param v] is one of [param rooms]: in front of a room, not beside it. Its next
## window may belong to the stairwell.
static func contains(rooms: Array[Rect2], v: Vector3) -> bool:
	var at := Vector2(v.x, v.z)
	for r: Rect2 in rooms:
		if not r.has_point(at):
			continue
		var out := (r.position - at).max(at - r.end) + Vector2.ONE * WALL
		if r == EVERYWHERE or minf(out.x, out.y) < BESIDE:
			return true
	return false


## Blender x and y ranges -> rectangle in x and z.
static func _ground(x: Array, y: Array) -> Rect2:
	return Rect2(x[0], -float(y[1]), float(x[1]) - float(x[0]), float(y[1]) - float(y[0]))


## The surfaces of [param mesh] of model [param key] in one, with the panes of its rooms
## ([method SurfaceMerger.merge]).
static func merged(mesh: ArrayMesh, root: Node, key: String, tiled: bool) -> ArrayMesh:
	return SurfaceMerger.merge(mesh, tiled, of(key, root), has_guests(key))
