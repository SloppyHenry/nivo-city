class_name ServerSpawn
extends RefCounted
## Spawn point of new players in multiplayer: the street at the map's player start (without
## a set start: at the map center), at ground level: never in a tunnel, on a bridge or in a
## river or lake ([WaterDry]). Their first movement only counts from here.


## Abschnitt `lage` {x, z, yaw, modus}.
static func of(map: MapData) -> Dictionary:
	var at := BuildPlayer.start_point(map, Vector2(map.bounds.get_center()))
	var street := WaterDry.spawn(map, at)  # street at ground level, not in water or a tunnel
	if street.is_empty():
		street = MapGeometry.nearest_street(map, at, true)
	if street.is_empty():
		return {"x": at.x, "z": at.y, "yaw": 0.0, "modus": PlayerModeSwitch.Mode.FUSS}
	var pos: Vector2 = street["pos"]
	var dir: Vector2 = street["dir"]
	var yaw := atan2(dir.x, dir.y)
	return {"x": pos.x, "z": pos.y, "yaw": yaw, "modus": PlayerModeSwitch.Mode.AUTO}


## Like [method of], plus `reihum`: one spot per player start when the map has several
## ([MapStarts]); joining players are spread over them in turn ([method choose]).
static func of_all(map: MapData) -> Dictionary:
	var out := of(map)
	var starts := MapStarts.all(map)
	if starts.size() < 2:
		return out
	var list: Array[Dictionary] = []
	for s: Dictionary in starts:
		list.append(_spot(map, s))
	out["reihum"] = list
	out["naechster"] = 0
	return out


## The spot a joining player starts at: in turn over [param spawn]'s `reihum`, otherwise
## [param spot] (own apartment or the single start).
static func choose(spot: Dictionary, spawn: Dictionary) -> Dictionary:
	var list: Array = spawn.get("reihum", [])
	if list.size() < 2:
		return spot
	var i := int(spawn.get("naechster", 0)) % list.size()
	spawn["naechster"] = i + 1
	return list[i]


static func _spot(map: MapData, s: Dictionary) -> Dictionary:
	var at := Vector2(float(s["x"]), float(s["z"]))
	var yaw := deg_to_rad(float(s["rot"]))
	if str(s["modus"]) == "fuss":
		return {"x": at.x, "z": at.y, "yaw": yaw, "modus": PlayerModeSwitch.Mode.FUSS}
	var street := MapGeometry.nearest_street(map, at, true)
	if street.is_empty():
		return {"x": at.x, "z": at.y, "yaw": yaw, "modus": PlayerModeSwitch.Mode.FUSS}
	var pos: Vector2 = street["pos"]
	return {"x": pos.x, "z": pos.y, "yaw": yaw, "modus": PlayerModeSwitch.Mode.AUTO}
