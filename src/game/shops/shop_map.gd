class_name ShopMap
extends RefCounted
## The shops and vending machines of a city: built from the building placements the same way
## on every client and on the server ([ShopRules.place]), so a shop id names the same place
## everywhere. Each site: {id, art, gebaeude, x, z (counter spot), px, pz (machine or door),
## ox, oz (facing out), y (ground height there), breite (door width)}.

## Door width without entrance data (m).
const DEFAULT_WIDTH := 1.2

## All sites, shops first.
var sites: Array[Dictionary] = []
## The pubs and clubs with their stands.
var venues: NightVenues = null
var _by_id: Dictionary[String, Dictionary] = {}
## House of a shop: {xf: Transform3D, modell: "group/name"}.
var _houses: Dictionary[String, Dictionary] = {}
## Name with its business of every house whose shop follows the map ([StoreRefit]), by
## [method InteriorGame.site_id].
var refits: Dictionary[String, String] = {}


## The sites for [param buildings].
static func of(buildings: Array[GlbPlacement]) -> ShopMap:
	var map := ShopMap.new()
	map.venues = NightVenues.of(buildings)
	ArenaPlaces.add_to(map.venues)
	var models := PackedStringArray()
	var data := PackedFloat32Array()
	var heights := PackedFloat32Array()
	var grounds := PackedFloat32Array()
	var widths := PackedFloat32Array()
	var houses: Array[Dictionary] = []
	for b: GlbPlacement in buildings:
		var key := b.group + "/" + b.model
		var named := HouseKind.named(b)
		if StoreRefit.follows(key):
			map.refits[InteriorGame.site_id(key, b.transform)] = named
		var door := shop_door(b)
		if door.is_empty():
			continue
		houses.append({"xf": b.transform, "modell": key, "name": named})
		models.append(named)
		var at: Vector3 = door["pos"]
		var out: Vector2 = door["dir"]
		data.append_array([at.x, at.z, out.x, out.y, float(door["width"])])
		heights.append(at.y)
		grounds.append(b.transform.origin.y)
		widths.append(float(door["width"]))
	for raw: Variant in ShopRules.place(models, data):
		if not raw is Dictionary:
			continue
		var site: Dictionary = raw
		site["gebaeude"] = int(site["gebaeude"])
		site["y"] = heights[site["gebaeude"]]
		if float(site.get("hoch", 0.0)) > 0.0:
			site["y"] = grounds[site["gebaeude"]] + float(site["hoch"])
		site["breite"] = widths[site["gebaeude"]]
		map.sites.append(site)
		map._by_id[str(site["id"])] = site
		map._houses[str(site["id"])] = houses[site["gebaeude"]]
	return map


## The site [param id]; {} if there is none.
func site(id: String) -> Dictionary:
	return _by_id.get(id, {})


## Transform of the house of shop [param id].
func frame_of(id: String) -> Transform3D:
	return _houses[id]["xf"] if _houses.has(id) else Transform3D.IDENTITY


## Model "group/name" of the house of shop [param id]; "" if there is none.
func model_of(id: String) -> String:
	return str(_houses[id]["modell"]) if _houses.has(id) else ""


## The same with the business of the house ("group/name=business") where the map or its place
## chose one: what [StoreRules] plans the shop for.
func named_of(id: String) -> String:
	return str(_houses[id]["name"]) if _houses.has(id) else ""


## The door of the sales room of [param b] if it has one, else its [method entrance].
static func shop_door(b: GlbPlacement) -> Dictionary:
	var door := StoreRules.door(b.group + "/" + b.model)
	if door.is_empty():
		return entrance(b)
	var out := b.transform.basis * Vector3(door["dir"].x, 0.0, door["dir"].y)
	var dir := Vector2(out.x, out.z).normalized()
	return {"pos": b.transform * (door["pos"] as Vector3), "dir": dir, "width": door["width"]}


## The world entrance of [param b]: {pos: Vector3, dir: Vector2 (out, unit), width}; from the
## model's entrance data, else the middle of the front facade (model −Z); {} without either.
static func entrance(b: GlbPlacement) -> Dictionary:
	var key := b.group + "/" + b.model
	if key == PartyShip.MODEL:  # no front door: the rules count from its origin
		var bow := -b.transform.basis.z
		return {"pos": b.transform.origin, "dir": Vector2(bow.x, bow.z), "width": DEFAULT_WIDTH}
	if BuildingAssets.exists(key):
		for e: Dictionary in BuildingAssets.entrances(key):
			var local: Vector2 = e["dir"]
			var out := b.transform.basis * Vector3(local.x, 0.0, local.y)
			var dir := Vector2(out.x, out.z)
			if dir.length_squared() > 1e-6:
				var pos: Vector3 = b.transform * (e["pos"] as Vector3)
				return {"pos": pos, "dir": dir.normalized(), "width": float(e["width"])}
	if b.footprint.is_empty():
		return {}
	var fwd := Vector2(-b.transform.basis.z.x, -b.transform.basis.z.z)
	if fwd.length_squared() < 1e-6:
		return {}
	fwd = fwd.normalized()
	var mid := Vector2.ZERO
	for p: Vector2 in b.footprint:
		mid += p
	mid /= b.footprint.size()
	var depth := 0.0
	for p: Vector2 in b.footprint:
		depth = maxf(depth, (p - mid).dot(fwd))
	var front := mid + fwd * depth
	var pos := Vector3(front.x, b.transform.origin.y, front.y)
	return {"pos": pos, "dir": fwd, "width": DEFAULT_WIDTH}
