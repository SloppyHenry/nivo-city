class_name StreetSolids
extends RefCounted
## The solid parts of bridges and tunnels as lines and columns: railings where
## [BridgeRailModel] or [BridgeMesher] shows them, tunnel walls ([TunnelMesher]) and piers.

## Corner points of a line at least this often (m).
const STEP := 4.0


static func add_all(into: SolidWorld, graph: StreetGraph, plan: StreetPlanData) -> void:
	for poly: StreetPlanData.Poly in plan.bridges:
		var span := BridgeDecks.rails(plan, poly)
		_edges(into, poly.points, span.x, span.y, StreetGraph.band_half(BridgeDecks.CLS))
	var idx := plan.kind_index
	if idx == null or not idx.active:
		_old_bridges(into, graph)
		return
	for r: StreetPlanData.Poly in idx.polys:
		var half := StreetGraph.band_half(maxi(r.cls, 0))
		for run: Array in StreetKind.runs(r.kinds, StreetKind.BRIDGE):
			_edges(into, r.points, float(run[0]), float(run[1]), half)
		# The walls run through the portals too, those are as wide as the tube.
		for run: Array in StreetKind.runs(r.kinds, StreetKind.TUNNEL):
			var tube := TunnelMesher.half_of(r.cls) + SolidWorld.THIN
			_edges(into, r.points, float(run[0]), float(run[1]), tube, TunnelMesher.HEIGHT)
	_piers(into, idx)


## Both edges of [param pts] between stations [param a] and [param b], [param half] m beside
## the middle.
static func _edges(
	into: SolidWorld, pts: Array[Vector3], a: float, b: float, half: float, top := BridgeMesher.RAIL
) -> void:
	var end := minf(b, StreetMesher.path_length(pts))
	var n := maxi(1, ceili((end - a) / STEP))
	if end - a < 0.5:
		return
	for side: float in [-1.0, 1.0]:
		var line := PackedVector3Array()
		for i: int in n + 1:
			var at := StreetMesher.point_at(pts, lerpf(a, end, float(i) / n))
			line.append(BridgeMesher.edge_point(at, half * side))
		into.add_line(line, top)


## Maps without construction kinds: every edge high above the ground is a bridge.
static func _old_bridges(into: SolidWorld, graph: StreetGraph) -> void:
	var ground := GroundHeight.new()
	for e: StreetGraph.Edge in graph.edges:
		var length := StreetMesher.path_length(e.points)
		var start := NAN
		var s := 0.0
		while s <= length + BridgeMesher.STEP:
			var high := false
			if s <= length:
				var p: Vector3 = StreetMesher.point_at(e.points, s)[0]
				high = BridgeMesher._is_bridge(p, ground.height_at(p.x, p.z), null)
			if high and is_nan(start):
				start = s
			elif not high and not is_nan(start):
				var half := StreetGraph.band_half(e.cls)
				_edges(into, e.points, start, s - BridgeMesher.STEP, half)
				start = NAN
			s += BridgeMesher.STEP


static func _piers(into: SolidWorld, idx: StreetKindIndex) -> void:
	if idx.field == null:
		return
	var ground := func(x: float, z: float) -> float: return idx.field.height_at(x, z)
	var feet: Array[Transform3D] = []
	for p: Array in idx.piers:
		var q: Vector3 = p[0]
		var half := StreetGraph.band_half(maxi(int(p[3]) if p.size() > 3 else 0, 0))
		var floor_y := idx.field.height_at(q.x, q.z)
		if BridgePierModel.covers(q.y - floor_y):
			for part: Array in BridgePierModel.parts(q, p[1], half * 2.0, ground):
				if part[0] == SolidShapes.PIER_PATH:
					feet.append(part[1])
			continue
		var lat := BridgeMesher._lat([q, p[1]]) * half * 0.55
		for side: float in [-1.0, 1.0]:
			var c := Vector3(q.x, floor_y, q.z) + lat * side
			var ahead := Vector3((p[1] as Vector2).x, 0.0, (p[1] as Vector2).y) * 0.1
			var line := PackedVector3Array([c - ahead, c + ahead])
			into.add_line(line, maxf(q.y - floor_y - 1.0, 0.0), BridgeMesher.PILLAR_HALF)
	into.add_models(SolidShapes.PIER, feet)
