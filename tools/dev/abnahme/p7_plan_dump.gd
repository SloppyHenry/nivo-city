class_name P7PlanDump
extends RefCounted
## Street plan as a file (editor plan of the street engine run), so the seams can be
## measured headless without starting the build mode: `.tmp/p7_neontal.plan`.

const FILE := "res://.tmp/p7_neontal.plan"


static func save(plan: StreetPlanData) -> void:
	var d := {
		"half": plan.half_extent,
		"grade": plan.max_grade,
		"roads": _polys(plan.roads),
		"tracks": _polys(plan.tracks),
		"bridges": _polys(plan.bridges),
		"canal": plan.canal_rect,
		"stops": plan.stops,
		"plazas": _plazas(plan.plazas),
		"areas": _areas(plan.areas),
		"gates": _points(plan.gates),
		"culs": _points(plan.cul_de_sacs),
	}
	var f := FileAccess.open(FILE, FileAccess.WRITE)
	f.store_var(d)


static func load_plan() -> StreetPlanData:
	var f := FileAccess.open(FILE, FileAccess.READ)
	if f == null:
		return null
	var d: Dictionary = f.get_var()
	var plan := StreetPlanData.new()
	plan.half_extent = d["half"]
	plan.max_grade.assign(d["grade"])
	plan.roads = _unpolys(d["roads"])
	plan.tracks = _unpolys(d["tracks"])
	plan.bridges = _unpolys(d["bridges"])
	plan.canal_rect = d["canal"]
	plan.stops.assign(d["stops"])
	for r: Array in d["plazas"]:
		var p := StreetPlanData.Plaza.new()
		p.name = r[0]
		p.center = r[1]
		p.kind = r[2]
		p.radius = r[3]
		p.rx = r[4]
		p.ry = r[5]
		p.angle_deg = r[6]
		plan.plazas.append(p)
	for r: Array in d["areas"]:
		var a := StreetPlanData.Area.new()
		a.name = r[0]
		a.rect = r[1]
		a.polygon = r[2]
		plan.areas.append(a)
	plan.gates = _unpoints(d["gates"])
	plan.cul_de_sacs = _unpoints(d["culs"])
	return plan


static func _polys(list: Array[StreetPlanData.Poly]) -> Array:
	var out: Array = []
	for r: StreetPlanData.Poly in list:
		out.append([r.cls, r.name, PackedVector3Array(r.points), r.seg, r.fixed])
	return out


static func _unpolys(rows: Array) -> Array[StreetPlanData.Poly]:
	var out: Array[StreetPlanData.Poly] = []
	for row: Array in rows:
		var r := StreetPlanData.Poly.new()
		r.cls = row[0]
		r.name = row[1]
		r.points.assign(Array(row[2]))
		r.seg = row[3]
		r.fixed = row[4]
		out.append(r)
	return out


static func _points(list: Array[StreetPlanData.Point]) -> Array:
	var out: Array = []
	for p: StreetPlanData.Point in list:
		out.append([p.name, p.point, p.radius])
	return out


static func _unpoints(rows: Array) -> Array[StreetPlanData.Point]:
	var out: Array[StreetPlanData.Point] = []
	for row: Array in rows:
		var p := StreetPlanData.Point.new()
		p.name = row[0]
		p.point = row[1]
		p.radius = row[2]
		out.append(p)
	return out


static func _plazas(list: Array[StreetPlanData.Plaza]) -> Array:
	var out: Array = []
	for p: StreetPlanData.Plaza in list:
		out.append([p.name, p.center, p.kind, p.radius, p.rx, p.ry, p.angle_deg])
	return out


static func _areas(list: Array[StreetPlanData.Area]) -> Array:
	var out: Array = []
	for a: StreetPlanData.Area in list:
		out.append([a.name, a.rect, a.polygon])
	return out
