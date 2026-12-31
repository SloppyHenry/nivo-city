class_name MapPlan
extends RefCounted
## Bridge between map and street plan: [method to_plan] turns a
## [MapData] into the [StreetPlanData] the city build already knows; [method from_plan]
## is the way back for the converter (`tools/dev/karten/map_convert_neontal.gd`).

const ROUND := 0.0001
const PARK_CLASSES: Array[String] = ["FOOTPATH", "GRAVEL", "FOREST"]


## Street plan from [map]; [ground] provides the heights of squares and gates.
static func to_plan(map: MapData, ground: GroundHeight) -> StreetPlanData:
	var plan := StreetPlanData.new()
	plan.half_extent = map.half_extent
	if not map.max_grade.is_empty():
		plan.max_grade = StreetGrades.filled(map.max_grade)
	var pos := {}
	for n: Dictionary in map.nodes:
		pos[int(n["id"])] = Vector3(float(n["x"]), float(n["y"]), float(n["z"]))
	for i: int in map.segments.size():
		var s := map.segments[i]
		var poly := _poly(s, pos)
		poly.seg = i
		poly.ends = Vector2i(int(s["a"]), int(s["b"]))
		match str(s["kind"]):
			"gleis":
				plan.tracks.append(poly)
			"bruecke":
				plan.bridges.append(poly)
			_:
				plan.roads.append(poly)
	for p: Dictionary in map.plazas:
		plan.plazas.append(_plaza(p, ground))
	for a: Dictionary in map.areas:
		plan.areas.append(_area(a))
	for g: Dictionary in map.gates:
		plan.gates.append(_point(g, ground, 0.0))
	for c: Dictionary in map.cul_de_sacs:
		plan.cul_de_sacs.append(_point(c, ground, float(c.get("radius", 0.0))))
	plan.stops = map.stops.duplicate(true)
	if map.canal.size() == 4:
		plan.canal_rect = Rect2(
			map.canal[0], map.canal[1], map.canal[2] - map.canal[0], map.canal[3] - map.canal[1]
		)
	return plan


static func _poly(s: Dictionary, pos: Dictionary) -> StreetPlanData.Poly:
	var p := StreetPlanData.Poly.new()
	p.cls = -1 if s["kind"] == "gleis" else int(StreetPlanData.CLASS_NAMES.get(s["class"], -1))
	p.name = str(s.get("name", ""))
	p.name_en = str(s.get("name_en", ""))
	p.forced = StreetKind.forced_of(s)
	p.portal = TunnelPortal.style_of(s)
	p.points.append(pos[int(s["a"])])
	for q: Array in s["points"]:
		p.points.append(Vector3(float(q[0]), float(q[2]), float(q[1])))
	p.points.append(pos[int(s["b"])])
	_follow_alignment(p, s)
	var prof: Variant = s.get(SegmentProfile.KEY)
	if prof != null:
		var line := PackedVector2Array()
		for q: Vector3 in p.points:
			line.append(Vector2(q.x, q.z))
		if SegmentProfile.valid(prof, SegmentProfile.length(line)):
			p.points = SegmentProfile.apply(line, prof)
			p.fixed = true
	return p


## Points from the stored alignment (`trasse`), heights linear between the nodes.
static func _follow_alignment(p: StreetPlanData.Poly, s: Dictionary) -> void:
	if not s.has(SegmentTrasse.KEY):
		return
	var a := p.points[0]
	var b := p.points[p.points.size() - 1]
	var line := SegmentTrasse.line_of(s, Vector2(a.x, a.z), Vector2(b.x, b.z))
	if line.size() < 2:
		return
	var total := maxf(SegmentProfile.length(line), 1e-6)
	var pts: Array[Vector3] = []
	var run := 0.0
	for i: int in line.size():
		if i > 0:
			run += line[i - 1].distance_to(line[i])
		pts.append(Vector3(line[i].x, lerpf(a.y, b.y, run / total), line[i].y))
	pts[0] = a
	pts[pts.size() - 1] = b
	p.points = pts


static func _plaza(d: Dictionary, ground: GroundHeight) -> StreetPlanData.Plaza:
	var pl := StreetPlanData.Plaza.new()
	pl.name = str(d.get("name", ""))
	var x := float(d["x"])
	var z := float(d["z"])
	pl.center = Vector3(x, ground.height_at(x, z), z)
	pl.kind = str(d["kind"])
	pl.radius = float(d["radius"])
	pl.rx = float(d["rx"])
	pl.ry = float(d["ry"])
	pl.angle_deg = float(d["angle_deg"])
	return pl


static func _area(d: Dictionary) -> StreetPlanData.Area:
	var a := StreetPlanData.Area.new()
	a.name = str(d["name"])
	var r: Array = d["rect"]
	a.rect = Rect2(float(r[0]), float(r[1]), float(r[2]) - float(r[0]), float(r[3]) - float(r[1]))
	for q: Array in d.get("polygon", []):
		a.polygon.append(Vector2(float(q[0]), float(q[1])))
	return a


static func _point(d: Dictionary, ground: GroundHeight, radius: float) -> StreetPlanData.Point:
	var p := StreetPlanData.Point.new()
	p.name = str(d.get("name", ""))
	var x := float(d["x"])
	var z := float(d["z"])
	p.point = Vector3(x, ground.height_at(x, z), z)
	p.radius = radius
	return p


## Rounds to 0.1 mm: small, stable files without visible difference.
static func rnd(v: float) -> float:
	return snappedf(v, ROUND)


## Enter nodes and segments from the plan into [map] (order per list is kept).
static func from_plan(plan: StreetPlanData, map: MapData) -> void:
	var ids := {}
	var all: Array = []
	for r: StreetPlanData.Poly in plan.roads:
		all.append([r, "parkweg" if _is_park(r.cls) else "strasse"])
	for r: StreetPlanData.Poly in plan.tracks:
		all.append([r, "gleis"])
	for r: StreetPlanData.Poly in plan.bridges:
		all.append([r, "bruecke"])
	for e: Array in all:
		map.segments.append(_segment(e[0], e[1], ids, map))
	map.half_extent = plan.half_extent
	map.max_grade = plan.max_grade.duplicate()
	_copy_rest(plan, map)


static func _is_park(cls: int) -> bool:
	for n: String in PARK_CLASSES:
		if StreetPlanData.CLASS_NAMES[n] == cls:
			return true
	return false


static func _node_id(p: Vector3, ids: Dictionary, map: MapData) -> int:
	var key := Vector3(rnd(p.x), rnd(p.y), rnd(p.z))
	if not ids.has(key):
		ids[key] = map.nodes.size()
		map.nodes.append({"id": map.nodes.size(), "x": key.x, "z": key.z, "y": key.y})
	return ids[key]


static func _segment(
	r: StreetPlanData.Poly, kind: String, ids: Dictionary, map: MapData
) -> Dictionary:
	var cname := "GLEIS" if kind == "gleis" else ""
	for k: String in StreetPlanData.CLASS_NAMES:
		if StreetPlanData.CLASS_NAMES[k] == r.cls:
			cname = k
	var inner: Array = []
	for i: int in range(1, r.points.size() - 1):
		inner.append([rnd(r.points[i].x), rnd(r.points[i].z), rnd(r.points[i].y)])
	var seg := {
		"id": map.segments.size(),
		"a": _node_id(r.points[0], ids, map),
		"b": _node_id(r.points[r.points.size() - 1], ids, map),
		"class": cname,
		"kind": kind,
		"name": r.name,
		"points": inner,
	}
	if not r.name_en.is_empty():
		seg["name_en"] = r.name_en
	StreetKind.set_forced(seg, r.forced)
	TunnelPortal.set_style(seg, r.portal)
	return seg


static func _copy_rest(plan: StreetPlanData, map: MapData) -> void:
	for pl: StreetPlanData.Plaza in plan.plazas:
		(
			map
			. plazas
			. append(
				{
					"name": pl.name,
					"x": pl.center.x,
					"z": pl.center.z,
					"kind": pl.kind,
					"radius": pl.radius,
					"rx": pl.rx,
					"ry": pl.ry,
					"angle_deg": pl.angle_deg,
				}
			)
		)
	for a: StreetPlanData.Area in plan.areas:
		var poly: Array = []
		for q: Vector2 in a.polygon:
			poly.append([q.x, q.y])
		var rc := a.rect
		map.areas.append(
			{
				"name": a.name,
				"rect": [rc.position.x, rc.position.y, rc.end.x, rc.end.y],
				"polygon": poly
			}
		)
	for g: StreetPlanData.Point in plan.gates:
		map.gates.append({"name": g.name, "x": g.point.x, "z": g.point.z})
	for c: StreetPlanData.Point in plan.cul_de_sacs:
		map.cul_de_sacs.append({"x": c.point.x, "z": c.point.z, "radius": c.radius})
	var cr := plan.canal_rect
	if cr.size != Vector2.ZERO:
		map.canal = [cr.position.x, cr.position.y, cr.end.x, cr.end.y]
