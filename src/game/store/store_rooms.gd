class_name StoreRooms
extends RefCounted
## Puts the shops into the interiors of the houses: the shop doors for the [InteriorCatalog],
## the baked-in shelves a furnished sales room loses, and a [StoreView] in every open one.
## Houses furnished as a shop but without one get full shelves only.

## A door of the catalogue this close to a real one is that one (m).
const SAME_DOOR := 0.8
## The walls of the sales room stay: only what stands this far inside is cleared (m).
const INSET := 0.1
const CLEAR_FROM := 0.04
const CLEAR_TO := 2.45

var streamer: InteriorStreamer
var map: ShopMap
var kind_of: Callable
## Shop id per house ([method InteriorGame.site_id]).
var _by_house: Dictionary[String, String] = {}
var _views: Dictionary[int, StoreView] = {}


func _init(p_map: ShopMap, p_streamer: InteriorStreamer, p_kind_of: Callable) -> void:
	map = p_map
	streamer = p_streamer
	kind_of = p_kind_of
	for site: Dictionary in map.sites:
		var id := str(site["id"])
		if StoreRules.walkable(map.model_of(id), kind_of.call(str(site["art"]))):
			_by_house[InteriorGame.site_id(map.model_of(id), map.frame_of(id))] = id


## Keeps a view in every loaded sales room; returns the new ones.
func refresh() -> Array[StoreView]:
	var fresh: Array[StoreView] = []
	for i: int in _views.keys():
		if not is_instance_valid(_views[i]):
			_views.erase(i)
	for i: int in streamer.loaded():
		var room := streamer.room_of(i)
		if room == null or _views.has(i):
			continue
		var house := InteriorGame.site_id(streamer.site_key(i), streamer.site_transform(i))
		if not _by_house.has(house):
			_stock(i, room)
			continue
		var id := _by_house[house]
		var v := StoreView.create(id, map.model_of(id), kind_of.call(str(map.site(id)["art"])))
		if v == null:
			_by_house.erase(house)
			continue
		StoreLight.calm(room, v.plan)
		room.add_child(v)
		_views[i] = v
		fresh.append(v)
	for i: int in _views:
		var room := streamer.room_of(i)
		_views[i].visible = room != null and room.floor_of(room.to_global(Vector3(0, 0.3, 0))) == 0
	return fresh


## Goods on the shelves of a house furnished as a shop that no shop of the map has taken.
func _stock(site: int, room: InteriorRoom) -> void:
	var model := streamer.site_key(site)
	var own: Array = (StoreRules.rooms().get(model, {}) as Dictionary).get("eigen", [])
	if own.is_empty():
		return
	var kind: Dictionary = kind_of.call(str(own[0]))
	var v := StoreView.create("", model, kind) if not kind.is_empty() else null
	if v == null:
		return
	StoreLight.calm(room, v.plan)
	room.add_child(v)
	_views[site] = v


## The open view of shop [param id]; null if its house is not loaded.
func view(id: String) -> StoreView:
	for v: StoreView in _views.values():
		if is_instance_valid(v) and v.shop_id == id:
			return v
	return null


## The shop somebody at [param world] is in; null outside.
func around(world: Vector3) -> StoreView:
	for v: StoreView in _views.values():
		if is_instance_valid(v) and v.is_visible_in_tree() and v.inside(world):
			return v
	return null


## Gives [param catalog] the real doors of all houses with a sales room, the shop door first.
## A house without an entry becomes one.
static func fix_doors(catalog: InteriorCatalog) -> void:
	var rooms := StoreRules.rooms()
	for model: String in rooms:
		var door := StoreRules.door(model)
		var pos: Vector3 = door["pos"]
		pos.y = 0.0
		var shop := {"name": "laden", "pos": pos, "richtung": Vector3.FORWARD, "tiefe": 0.0}
		if not catalog.has(model):
			var made := {
				"art": "laden",
				"ganz": bool(rooms[model]["ganz"]),
				"tueren": [{"x": pos.x, "z": pos.z, "richtung": [0.0, -1.0], "name": "laden"}]
			}
			catalog.put(model, InteriorCatalog._normalized(made))
			continue
		var entry := catalog.entry(model).duplicate(true)
		var doors: Array[Dictionary] = [shop]
		for d: Dictionary in entry["tueren"]:
			if (d["pos"] as Vector3).distance_to(pos) < SAME_DOOR:
				shop["tiefe"] = d["tiefe"]
			elif _real(model, d["pos"]):
				doors.append(d)
		entry["tueren"] = doors
		catalog.put(model, entry)


static func _real(model: String, at: Vector3) -> bool:
	for e: Dictionary in BuildingAssets.entrances(model):
		var p: Vector3 = e["pos"]
		if Vector2(p.x - at.x, p.z - at.z).length() < SAME_DOOR:
			return true
	return false


## The box of baked-in furniture to clear in the house [param model]; empty for others.
static func cleared(model: String) -> AABB:
	var room: Dictionary = StoreRules.rooms().get(model, {})
	if room.is_empty():
		return AABB()
	var r: Array = room["raum"]
	var y := float(room["boden"])
	var box := AABB(Vector3(float(r[0]) + INSET, y + CLEAR_FROM, float(r[1]) + INSET), Vector3.ZERO)
	return box.expand(Vector3(float(r[2]) - INSET, y + CLEAR_TO, float(r[3]) - INSET))


## A house with a sales room is furnished by its shop ([StoreView]): takes the shelves baked into
## the model [param model] out of the lists of surfaces [param lists], but nothing on the ground
## [param spare]. False for all other houses.
static func clear(model: String, lists: Array, spare := Rect2()) -> bool:
	var box := cleared(model)
	if not box.has_volume():
		return false
	for list: Array in lists:
		for i: int in range(list.size() - 1, -1, -1):
			var left := InteriorSliceRust.clear(list[i][0], box, spare)
			if (left[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty():
				list.remove_at(i)
			else:
				list[i][0] = left
	return true
