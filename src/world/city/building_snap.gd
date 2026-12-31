class_name BuildingSnap
extends RefCounted
## Grid for the building editor: buildings snap with their front (local −Z) to the
## nearest street, the front edge flush with the sidewalk edge. Checks streets and
## overlap and fills rectangular areas with chosen models. Pure, testable. The placement
## rules are in Rust (`native/rust/src/house_snap`), shared with the map server.

const NATIVE := &"HouseSnapNative"
## Like `SNAP_DIST` in the Rust rules: up to here from the band edge a building snaps (m).
const SNAP_DIST := 40.0
## Meter grid (along the street and freely with Shift).
const GRID := 1.0
## Gap between two filled buildings (m).
const FILL_GAP := 1.0
## Length of the section that stands for a turning circle (m).
const CIRCLE_STUB := 0.5


## Street section: center line a-b, half width of roadway + sidewalk.
class Band:
	var a: Vector2
	var b: Vector2
	var half: float
	## Half roadway width without sidewalk (0 = unknown).
	var road := 0.0
	## Pedestrian zone: gates and market rows may stand here ([method under]).
	var on_foot := false

	func _init(from: Vector2, to: Vector2, half_width: float) -> void:
		a = from
		b = to
		half = half_width


## Sections of all street edges of [graph] (xz), then the turning circles.
static func bands_of(graph: StreetGraph) -> Array[Band]:
	var out: Array[Band] = []
	for e: StreetGraph.Edge in graph.edges:
		var half := StreetGraph.band_half(e.cls)
		for i: int in e.points.size() - 1:
			var p := e.points[i]
			var q := e.points[i + 1]
			var band := Band.new(Vector2(p.x, p.z), Vector2(q.x, q.z), half)
			band.road = StreetGraph.road_half(e.cls)
			band.on_foot = e.cls == StreetGraph.Class.PEDESTRIAN
			out.append(band)
	for e: StreetGraph.Edge in graph.edges:
		for end: int in 2:
			if graph.cul_nodes.has(e.a if end == 0 else e.b):
				out.append(_circle(e, end == 0))
	return out


## Turning circle at the start or end of [param e]: a very short, wide section.
static func _circle(e: StreetGraph.Edge, at_start: bool) -> Band:
	var n := e.points.size()
	var p := e.points[0 if at_start else n - 1]
	var q := e.points[1 if at_start else n - 2]
	var center := Vector2(p.x, p.z)
	var toward := center.direction_to(Vector2(q.x, q.z)) * CIRCLE_STUB
	var side := StreetGraph.band_half(e.cls) - StreetGraph.road_half(e.cls)
	var band := Band.new(center, center + toward, StreetRules.CUL_RADIUS + side)
	band.road = StreetRules.CUL_RADIUS
	return band


## The sections of [param bands] that model [param key] has to keep off.
static func under(key: String, bands: Array[Band]) -> Array[Band]:
	if not HouseKind.spans_lane(key):
		return bands
	return bands.filter(func(b: Band) -> bool: return not b.on_foot)


## The sections as the Rust rules read them: five floats each (a, b, half width).
static func pack(bands: Array[Band]) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(bands.size() * 5)
	for i: int in bands.size():
		var b := bands[i]
		out[i * 5] = b.a.x
		out[i * 5 + 1] = b.a.y
		out[i * 5 + 2] = b.b.x
		out[i * 5 + 3] = b.b.y
		out[i * 5 + 4] = b.half
	return out


static func snap_to_grid(p: Vector2, step: float = GRID) -> Vector2:
	return Vector2(snappedf(p.x, step), snappedf(p.y, step))


## Nearest section: {"index", "foot", "dist"}; index −1 without sections.
static func nearest(p: Vector2, bands: Array[Band]) -> Dictionary:
	return nearest_packed(p, pack(bands))


## Like [method nearest] for sections from [method pack].
static func nearest_packed(p: Vector2, bands: PackedFloat32Array) -> Dictionary:
	var n: PackedFloat32Array = ClassDB.class_call_static(NATIVE, &"nearest", p, bands)
	if n.is_empty():
		return {"index": -1, "foot": p, "dist": INF}
	return {"index": int(n[0]), "foot": Vector2(n[1], n[2]), "dist": n[3]}


## Placement for mouse point [p]: {"pos", "rot", "snapped"}.
static func snap(p: Vector2, rect: Rect2, bands: Array[Band]) -> Dictionary:
	return ClassDB.class_call_static(NATIVE, &"snap", p, rect, pack(bands))


## Placement at distance [t] along [band], on the side of point [side].
static func front_at(band: Band, t: float, side: Vector2, rect: Rect2) -> Dictionary:
	return ClassDB.class_call_static(NATIVE, &"front_at", band.a, band.b, band.half, t, side, rect)


## Like [method snap]; near a cross street the side also lines up with it ("corner"). If the
## spot is taken (junction, neighbor), the building slides along the street to the next free
## one. The result also has "free". [param turn]: extra rotation in degrees.
static func snap_free(
	p: Vector2, rect: Rect2, bands: Array[Band], taken: Array[PackedVector2Array], turn: float = 0.0
) -> Dictionary:
	return ClassDB.class_call_static(NATIVE, &"snap_free", p, rect, pack(bands), taken, turn)


static func rotate_step(rot: float, step: float = 90.0) -> float:
	return fposmod(rot + step, 360.0)


## Footprint in world xz for placement [pos]/[rot] and model rectangle [rect].
static func footprint(pos: Vector2, rot: float, rect: Rect2) -> PackedVector2Array:
	var entry := {"x": pos.x, "z": pos.y, "rot": rot}
	return BuildingOverrides.footprint_of(BuildingOverrides.transform_of(entry), rect)


## true if [poly] reaches into a street band (roadway + sidewalk).
static func collides(poly: PackedVector2Array, bands: Array[Band]) -> bool:
	return collides_packed(poly, pack(bands))


## Like [method collides] for sections from [method pack].
static func collides_packed(poly: PackedVector2Array, bands: PackedFloat32Array) -> bool:
	return ClassDB.class_call_static(NATIVE, &"collides", poly, bands)


## Valid: doesn't reach onto the street and overlaps nothing from [taken].
static func is_free(
	poly: PackedVector2Array, bands: Array[Band], taken: Array[PackedVector2Array]
) -> bool:
	return not collides(poly, bands) and not GlbPlacement.overlaps(poly, taken)


## Fills polygon [area] (xz) with models from [keys] ([rects]: key -> Rect2), see [BuildingFiller].
## [taken] gets the new footprints added. Returns entries {key,x,z,rot}.
static func fill(
	area: PackedVector2Array,
	keys: Array[String],
	rects: Dictionary,
	bands: Array[Band],
	taken: Array[PackedVector2Array],
	opts: Dictionary = {}
) -> Array[Dictionary]:
	return BuildingFiller.fill(area, keys, rects, bands, taken, opts)
