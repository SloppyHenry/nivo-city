class_name HomeAreaPick
extends RefCounted
## Room, wall or ceiling under the pointer in the apartment editor. The areas come from Rust
## ([method HomeRules.surface_areas]); only the ground storey is edited.


## Area of kind [param art] under [param screen]: {key, raum (-1 = none), name, at}; {} beside
## the home.
static func at(ctx: HomeEditorCtx, areas: Dictionary, art: String, screen: Vector2) -> Dictionary:
	var level := HomeEditorSnap.FLOOR_Y + (ctx.room_h if art == "decke" else 0.0)
	var hit: Variant = ctx.cam.plane_hit(screen, ctx.frame.global_position.y + level)
	var spot: Vector3 = ctx.frame.to_local(hit as Vector3) if hit is Vector3 else Vector3.INF
	if art == "wand":
		var wall := _wall_hit(ctx, areas, screen)
		return wall if not wall.is_empty() else _nearest_wall(areas, spot)
	var r := room_at(areas, spot)
	if r.is_empty():
		return {}
	var nr := int(r["nr"])
	return {"key": "%s:r%d" % [art, nr], "raum": nr, "name": str(r["name"]), "at": spot}


static func room_at(areas: Dictionary, spot: Vector3) -> Dictionary:
	for r: Dictionary in areas.get("raeume", []):
		if int(r["ebene"]) != 0:
			continue
		for q: Array in r["rects"]:
			if spot.x >= q[0] and spot.x <= q[2] and spot.z >= q[1] and spot.z <= q[3]:
				return r
	return {}


## The first wall face the pointer's ray meets from the front.
static func _wall_hit(ctx: HomeEditorCtx, areas: Dictionary, screen: Vector2) -> Dictionary:
	var ray := ctx.ray(screen)
	var best := {}
	var best_t := INF
	for w: Dictionary in areas.get("waende", []):
		var n := Vector3(float(w["n"][0]), 0.0, float(w["n"][1]))
		var speed := ray[1].dot(n)
		if int(w["ebene"]) != 0 or speed > -0.001:
			continue
		for s: Array in w["strecken"]:
			var a := Vector3(float(s[0]), 0.0, float(s[1]))
			var b := Vector3(float(s[2]), 0.0, float(s[3]))
			var t := (a - ray[0]).dot(n) / speed
			var p := ray[0] + ray[1] * t
			var along := (p - a).dot((b - a).normalized())
			var top := HomeEditorSnap.FLOOR_Y + ctx.cam.wall_top(p, str(w["key"]))
			if t <= 0.0 or t >= best_t or p.y < 0.0 or p.y > top:
				continue
			if along >= 0.0 and along <= a.distance_to(b):
				best_t = t
				best = _wall(areas, w, p)
	return best


## Over the open floor: the nearest wall of that room (also one cut away in front).
static func _nearest_wall(areas: Dictionary, spot: Vector3) -> Dictionary:
	var room := room_at(areas, spot)
	var best := {}
	var best_d := INF
	for w: Dictionary in areas.get("waende", []) if not room.is_empty() else []:
		if w["raum"] == null or int(w["raum"]) != int(room["nr"]):
			continue
		for s: Array in w["strecken"]:
			var a := Vector3(float(s[0]), spot.y, float(s[1]))
			var b := Vector3(float(s[2]), spot.y, float(s[3]))
			var p := Geometry3D.get_closest_point_to_segment(spot, a, b)
			if p.distance_to(spot) < best_d:
				best_d = p.distance_to(spot)
				best = _wall(areas, w, p)
	return best


static func _wall(areas: Dictionary, w: Dictionary, p: Vector3) -> Dictionary:
	var nr := -1 if w["raum"] == null else int(w["raum"])
	var name := ""
	if nr >= 0:
		name = str((areas["raeume"] as Array)[nr]["name"])
	return {"key": str(w["key"]), "raum": nr, "name": name, "at": p}
