class_name StoreRefit
extends RefCounted
## Houses whose shop is furnished for the business chosen on the map (`ausstattung.rs`,
## "neu" in [method StoreRules.rooms]): the furniture and seats of the model leave the sales
## rooms, those of the plan come in. [StoreView] puts the furniture up. Thread-safe.

## Furniture hung on the inside of a wall belongs to the room too (m).
const EDGE := 0.15
const UP := 3.0


## Whether the shop of [param model] ("group/name", with or without its business) follows the map.
static func follows(model: String) -> bool:
	return bool(_room(model).get("neu", false))


## Name of the house [param b] for its plan: with its business if it follows the map.
static func named(b: GlbPlacement) -> String:
	var key := b.group + "/" + b.model
	return HouseKind.named(b) if follows(key) else key


## Ground rectangles (x, z) of all sales rooms of [param model].
static func areas(model: String) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var room := _room(model)
	if room.is_empty():
		return out
	for r: Array in [room["raum"]] + (room.get("weitere", []) as Array):
		var rect := Rect2(float(r[0]), float(r[1]), 0, 0)
		rect.end = Vector2(float(r[2]), float(r[3]))
		out.append(rect)
	return out


## Whether [param at] (model space) is in a sales room of [param model] that follows the map.
static func holds(model: String, at: Vector3) -> bool:
	if not follows(model):
		return false
	var up := at.y - float(_room(model)["boden"])
	if up < -EDGE or up > UP:
		return false
	return areas(model).any(
		func(r: Rect2) -> bool: return r.grow(EDGE).has_point(Vector2(at.x, at.z))
	)


## The furniture [param groups] ([method HouseList.read]) of [param model] without what stands in
## such a sales room.
static func emptied(model: String, groups: Array[Dictionary]) -> Array[Dictionary]:
	if not follows(model):
		return groups
	var out: Array[Dictionary] = []
	for g: Dictionary in groups:
		var left: Array[Transform3D] = []
		for xf: Transform3D in g["xfs"]:
			if not holds(model, xf.origin):
				left.append(xf)
		if not left.is_empty():
			g["xfs"] = left
			out.append(g)
	return out


## The furniture models of the plan [param plan] as groups for [HouseFurniture].
static func pieces(plan: Dictionary) -> Array[Dictionary]:
	var names := []
	var places := []
	for o: Dictionary in plan.get("orte", []):
		if not names.has(o["teil"]):
			names.append(o["teil"])
		places.append([names.find(o["teil"]), 0, o["x"], -float(o["z"]), o["y"], o["grad"]])
	return HouseList.read({HouseList.EXTRA: {"teile": names, "orte": places}})


## The seats of the plan for the house [param model] (with its business) as in
## [method BuildingPlaces.seats].
static func seats(model: String) -> Array:
	var out := []
	for s: Array in _plan_of(model).get("sitze", []):
		var pos := Vector3(float(s[0]), float(s[1]), float(s[2]))
		out.append({"art": BuildingPlaces.SEAT, "etage": 0, "pos": pos, "rot": float(s[3])})
	return out


static func _plan_of(model: String) -> Dictionary:
	return StoreRules.plan(model, "") if follows(model) else {}


static func _room(model: String) -> Dictionary:
	return StoreRules.rooms().get(model.get_slice("=", 0), {})
