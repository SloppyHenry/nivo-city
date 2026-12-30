class_name MapGeometry
extends RefCounted
## Geometry from the map data, shared by plan, street point and overlay.
## Pure: only [MapData] in, numbers and point lists out.


## Roadway width in m for a segment (classes see [StreetGraph.ROAD_WIDTH]).
static func width_of(seg: Dictionary) -> float:
	var kind := str(seg.get("kind", ""))
	if kind == "gleis":
		return 3.0
	if kind == "bruecke":
		return 12.0
	var cls := int(StreetPlanData.CLASS_NAMES.get(str(seg.get("class", "")), -1))
	if cls < 0:
		return 3.0
	return StreetGraph.ROAD_WIDTH[clampi(cls, 0, StreetGraph.ROAD_WIDTH.size() - 1)]


## Polyline of the segment in xz (end nodes and inner points); empty if a node is missing.
static func polyline(seg: Dictionary, index: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	if not index.has(int(seg["a"])) or not index.has(int(seg["b"])):
		return out
	out.append(index[int(seg["a"])])
	for pt: Array in seg.get("points", []):
		out.append(Vector2(float(pt[0]), float(pt[1])))
	out.append(index[int(seg["b"])])
	return out


## Knoten-ID → Position (xz).
static func node_index(map: MapData) -> Dictionary:
	var idx := {}
	for n: Dictionary in map.nodes:
		idx[int(n["id"])] = Vector2(float(n["x"]), float(n["z"]))
	return idx


## Nearest point on the streets (no track, no park path) to [p]:
## {pos: Vector2, dir: Vector2}; empty without a street. [dir] is the driving direction (length 1).
## [param skip_tunnels] leaves out streets built as tunnel (spawn points).
static func nearest_street(map: MapData, p: Vector2, skip_tunnels: bool = false) -> Dictionary:
	var idx := node_index(map)
	var best := {}
	var best_d := INF
	for seg: Dictionary in map.segments:
		if str(seg.get("kind", "")) != "strasse":
			continue
		if skip_tunnels and str(seg.get(StreetKind.KEY, "")) == "tunnel":
			continue
		var line := polyline(seg, idx)
		for i: int in range(line.size() - 1):
			var a := line[i]
			var b := line[i + 1]
			var q := Geometry2D.get_closest_point_to_segment(p, a, b)
			var d := q.distance_squared_to(p)
			if d < best_d and a.distance_squared_to(b) > 0.0001:
				best_d = d
				best = {"pos": q, "dir": (b - a).normalized()}
	return best


## [method nearest_street] for all places [param at] at once (a whole city of houses in no time).
static func nearest_streets(map: MapData, at: PackedVector2Array) -> Array[Dictionary]:
	const NATIVE := &"NearestStreetNative"
	var out: Array[Dictionary] = []
	if not ClassDB.class_exists(NATIVE):
		for p: Vector2 in at:
			out.append(nearest_street(map, p))
		return out
	var idx := node_index(map)
	var pieces := PackedVector2Array()
	for seg: Dictionary in map.segments:
		if str(seg.get("kind", "")) != "strasse":
			continue
		var line := polyline(seg, idx)
		for i: int in range(line.size() - 1):
			pieces.append(line[i])
			pieces.append(line[i + 1])
	var found: PackedVector2Array = ClassDB.class_call_static(NATIVE, &"find", pieces, at)
	for i: int in at.size():
		out.append({} if found.is_empty() else {"pos": found[2 * i], "dir": found[2 * i + 1]})
	return out


## Color of an area (stable by name, from [NeonPalette.NEON_COLORS]), with opacity [alpha].
static func area_color(area_name: String, alpha: float) -> Color:
	var c: Color = NeonPalette.NEON_COLORS[absi(area_name.hash()) % NeonPalette.NEON_COLORS.size()]
	c.a = alpha
	return c


## Area outline as a point list: polygon, otherwise the rectangle; empty without either.
static func area_outline(area: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	for pt: Array in area.get("polygon", []):
		out.append(Vector2(float(pt[0]), float(pt[1])))
	if out.size() >= 3:
		return out
	var r: Array = area.get("rect", [])
	if r.size() != 4:
		return PackedVector2Array()
	return PackedVector2Array(
		[
			Vector2(r[0], r[1]),
			Vector2(r[2], r[1]),
			Vector2(r[2], r[3]),
			Vector2(r[0], r[3]),
		]
	)
