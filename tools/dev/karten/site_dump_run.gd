extends RefCounted
## Work of `site_dump.gd`.

const OUT := "res://.tmp/site_dump.json"


func write(args: PackedStringArray) -> void:
	for arg: String in args:
		if arg.begins_with("karte="):
			MapSource.active_dir = arg.trim_prefix("karte=")
	MapSource.reset()
	var basis := PlanBasis.of(CityBuildings.PLAN)
	var plan := CityPlan.plan_fresh(CityBuildings.PLAN)
	var data := {"houses": [], "blocks": [], "streets": [], "small": []}
	for p: GlbPlacement in plan.placements:
		var at := p.transform.origin
		var front := -p.transform.basis.z
		var row := {"key": "%s/%s" % [p.group, p.model], "area": p.area_name}
		row.merge({"at": _flat(at), "y": at.y, "front": _flat(front), "foot": _poly(p.footprint)})
		data["houses"].append(row)
	for p: GlbPlacement in plan.kit:
		var at := _flat(p.transform.origin)
		data["small"].append({"key": "%s/%s" % [p.group, p.model], "at": at})
	for b: BlockFinder.Block in basis.blocks():
		var free := b.clear if not b.clear.is_empty() else b.polygon
		var row := {"area": b.area_name, "y": b.base_height, "outer": b.outer}
		row.merge({"poly": _poly(b.polygon), "clear": _poly(free)})
		data["blocks"].append(row)
	for e: StreetGraph.Edge in basis.graph.edges:
		var line := []
		for q: Vector3 in e.points:
			line.append(_flat(q))
		data["streets"].append({"width": StreetGraph.ROAD_WIDTH[e.cls], "line": line})
	DirAccess.make_dir_recursive_absolute("res://.tmp")
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()
	print("SITE_DUMP Häuser=%d Blöcke=%d" % [plan.placements.size(), data["blocks"].size()])


static func _flat(v: Vector3) -> Array:
	return [snappedf(v.x, 0.01), snappedf(v.z, 0.01)]


static func _poly(poly: PackedVector2Array) -> Array:
	var out := []
	for v: Vector2 in poly:
		out.append([snappedf(v.x, 0.01), snappedf(v.y, 0.01)])
	return out
