class_name TerrainFollowNative
extends RefCounted
## Bridge to [code]StreetProfileNative[/code] (Rust): profiles for a whole plan or one
## line. Only call when [method TerrainFollow.native] is true.

## Band half width of rails in m (plateau at rail junctions).
const TRACK_HALF := 3.0


## Sets the heights of all streets and rails of [param plan] (lines with a stored profile
## stay); [param f] null = flat terrain.
static func apply(plan: StreetPlanData, f: HeightField) -> void:
	var polys: Array[StreetPlanData.Poly] = []
	polys.append_array(plan.roads)
	polys.append_array(plan.tracks)
	var lines: Array[PackedVector3Array] = []
	var fixed := PackedByteArray()
	var params := PackedFloat32Array()
	var nodes := PackedInt32Array()
	for r: StreetPlanData.Poly in polys:
		lines.append(PackedVector3Array(r.points))
		fixed.append((1 if r.fixed else 0) | (2 if r.forced != 0 else 0))
		params.append(TerrainFollow.limit_of(plan, r.cls))
		params.append(TRACK_HALF if r.cls < 0 else StreetGraph.band_half(r.cls))
		params.append(TerrainFollow.round_of(r.cls))
		nodes.append(r.ends.x)
		nodes.append(r.ends.y)
	var g := grid(f)
	var w := StreetKind.water(f)
	var out: Array = ClassDB.class_call_static(
		TerrainFollow.NATIVE, &"network", g[0], g[1], g[2], g[3], lines, fixed, params, nodes, w
	)
	for i: int in polys.size():
		if polys[i].fixed:
			continue
		var pts: Array[Vector3] = []
		pts.assign(out[i] as PackedVector3Array)
		polys[i].points = pts
	StreetKind.apply(plan, f)


## Profile of [param pts] between the heights of its first and last point: grade
## [param limit], plateaus [param flat_a]/[param flat_b] at the ends, rounding of [param cls].
static func line(
	f: HeightField, pts: Array[Vector3], limit: float, flat_a: float, flat_b: float, cls: int
) -> Array[Vector3]:
	var g := grid(f)
	var params := PackedFloat32Array([limit, flat_a, flat_b, TerrainFollow.round_of(cls)])
	var res: PackedVector3Array = ClassDB.class_call_static(
		TerrainFollow.NATIVE,
		&"line",
		g[0],
		g[1],
		g[2],
		g[3],
		PackedVector3Array(pts),
		params,
		StreetKind.water(f)
	)
	var out: Array[Vector3] = []
	out.assign(res)
	return out


## Raised or lowered line [param pts]: evenly between the heights of its ends, off the
## terrain, rounded at both ends ([param limit], [param cls] as in [method line]).
static func straight(pts: Array[Vector3], limit: float, cls: int) -> Array[Vector3]:
	var res: PackedVector3Array = ClassDB.class_call_static(
		TerrainFollow.NATIVE,
		&"straight",
		PackedVector3Array(pts),
		limit,
		2.0 * TerrainFollow.round_of(cls)
	)
	var out: Array[Vector3] = []
	out.assign(res)
	return out


## [heights, size, origin, cell] of [param f]; empty for null (flat).
static func grid(f: HeightField) -> Array:
	if f == null:
		return [PackedFloat32Array(), Vector2i.ZERO, Vector2.ZERO, HeightField.CELL]
	return [f.heights, Vector2i(f.cols, f.rows), f.origin, f.cell]
