class_name IndustryFence
extends RefCounted
## Fence around industrial businesses: bar grating on the lot boundary
## (block edge, slightly onto the sidewalk), posts every [constant POST_STEP] m,
## a neon handrail on top. One factory gate per business (`industrie/werkstor`) on the
## longest free edge; the fence stays open there. Pure; [IndustryFenceMesh] builds the mesh.

const GATE := "industrie/werkstor"
## Middle of the gate's two driveways left and right of the porter's lodge, their width and
## how far the gate reaches in from its front (m, front at -Z).
const LANES: Array[float] = [-5.0, 5.0]
const LANE_WIDTH := 5.5
const GATE_FRONT := -5.0
const OUTSET := 0.5
const HEIGHT := 2.4
const POST_STEP := 3.0
const POST := 0.12
## Smaller leftover areas get no fence (m²).
const MIN_LOT := 1500.0
## Step in which a gate spot is searched along an edge (from the center) (m).
const GATE_STEP := 4.0


## One factory gate per business lot in [lots], clear of [taken]; [gate]: footprint
## of the gate. Runs before the buildings so the entrance stays free.
static func plan_gates(
	lots: Array[PackedVector2Array],
	taken: Array[PackedVector2Array],
	gate: Rect2,
	cover: StreetCover = null
) -> Array[GlbPlacement]:
	var out: Array[GlbPlacement] = []
	var grid := FootprintGrid.new()
	grid.add_all(taken)
	for poly: PackedVector2Array in lots:
		var ring := _outset(poly)
		if ring.size() < 3:
			continue
		var g := _place_gate(ring, grid, gate, cover)
		if g != null:
			out.append(g)
	return out


## The [param lots] that are still industry: whoever paints another district over a block in the
## map editor ([param districts], [member MapData.districts]) takes its fence away as well.
static func still_industry(
	lots: Array[PackedVector2Array], districts: Array[Dictionary]
) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for lot: PackedVector2Array in lots:
		var painted := false
		for d: Dictionary in districts:
			if not IndustryBusinesses.is_industry(str(d["name"])):
				var at := Vector2(float(d["x"]), float(d["z"]))
				painted = painted or Geometry2D.is_point_in_polygon(at, lot)
		if not painted:
			out.append(lot)
	return out


## Fence lines around [lots], open at the [gates] (width from [gate]) and in front of
## building entrances ([param doors], optional) and where a street runs ([param roads], optional).
static func lines(
	lots: Array[PackedVector2Array],
	gates: Array[GlbPlacement],
	gate: Rect2,
	doors: DoorClearance = null,
	roads: RoadCover = null
) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for poly: PackedVector2Array in lots:
		var ring := _outset(poly)
		if ring.size() < 3:
			continue
		var parts: Array[PackedVector2Array] = [_closed(ring)]
		for g: GlbPlacement in gates:
			var c := _center(g)
			if Geometry2D.is_point_in_polygon(c, ring):
				var cut: Array[PackedVector2Array] = []
				for part: PackedVector2Array in parts:
					cut.append_array(_cut(part, _near.bind(c, gate.size.x * 0.5 + 1.0)))
				parts = cut
		if doors != null and doors.count() > 0:
			var free: Array[PackedVector2Array] = []
			for part: PackedVector2Array in parts:
				free.append_array(_cut(part, _in_door.bind(doors)))
			parts = free
		if roads != null:
			var beside: Array[PackedVector2Array] = []
			for part: PackedVector2Array in parts:
				beside.append_array(_cut(part, roads.on_road.bind(0.0)))
			parts = beside
		out.append_array(parts)
	return out


static func _outset(poly: PackedVector2Array) -> PackedVector2Array:
	var area := 0.0
	for i: int in poly.size():
		area += poly[i].cross(poly[(i + 1) % poly.size()]) * 0.5
	if absf(area) < MIN_LOT:
		return PackedVector2Array()
	var out := Geometry2D.offset_polygon(poly, OUTSET, Geometry2D.JOIN_MITER)
	return out[0] if out.size() == 1 else PackedVector2Array()


static func _closed(ring: PackedVector2Array) -> PackedVector2Array:
	var line := ring.duplicate()
	line.append(ring[0])
	return line


## Gate on the longest edge whose spot is free; front facing outward.
static func _place_gate(
	ring: PackedVector2Array, taken: FootprintGrid, r: Rect2, cover: StreetCover = null
) -> GlbPlacement:
	var order: Array = range(ring.size())
	order.sort_custom(func(a: int, b: int) -> bool: return _len(ring, a) > _len(ring, b))
	for i: int in order:
		var a := ring[i]
		var b := ring[(i + 1) % ring.size()]
		if a.distance_to(b) < r.size.x + 6.0:
			break
		var d := (b - a).normalized()
		var n := Vector2(-d.y, d.x)
		if Geometry2D.is_point_in_polygon(a.lerp(b, 0.5) + n, ring):
			n = -n
		var room := (a.distance_to(b) - r.size.x) * 0.5 - 2.0
		for k: int in int(room / GATE_STEP) * 2 + 1:
			var s := ((k + 1) / 2) * GATE_STEP * (1.0 if k % 2 == 0 else -1.0)
			var c := a.lerp(b, 0.5) + d * s - n * (r.size.y * 0.5 + OUTSET + 0.1)
			var p := _gate_at(c, n, r)
			if cover != null and cover.on_road_at_all(p.footprint):
				continue
			if not taken.overlaps(p.footprint):
				return p
	return null


static func _gate_at(c: Vector2, forward: Vector2, r: Rect2) -> GlbPlacement:
	var right := Vector2(-forward.y, forward.x)
	var origin := c - right * r.get_center().x + forward * r.get_center().y
	var p := GlbPlacement.new()
	p.group = GATE.get_slice("/", 0)
	p.model = GATE.get_slice("/", 1)
	p.transform = GlbPlacement.frame(origin, right, forward, 0.0)
	p.footprint = GlbPlacement.polygon_to_world(
		p.transform, BlockBuildingPlanner.rect_to_blender(r)
	)
	p.area_name = "INDUSTRIE"
	return p


static func _center(p: GlbPlacement) -> Vector2:
	var c := Vector2.ZERO
	for v: Vector2 in p.footprint:
		c += v / p.footprint.size()
	return c


static func _len(ring: PackedVector2Array, i: int) -> float:
	return ring[i].distance_to(ring[(i + 1) % ring.size()])


static func _near(v: Vector2, c: Vector2, r: float) -> bool:
	return v.distance_to(c) < r


static func _in_door(v: Vector2, doors: DoorClearance) -> bool:
	return doors.blocks(Vector3(v.x, 0.0, v.y), 0.3)


## Cuts every point for which [param blocked] (Vector2 -> bool) holds out of the line.
static func _cut(line: PackedVector2Array, blocked: Callable) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var cur := PackedVector2Array()
	for i: int in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		var steps := maxi(1, ceili(a.distance_to(b) / 0.5))
		for k: int in steps + 1:
			var v := a.lerp(b, float(k) / steps)
			if blocked.call(v):
				if cur.size() >= 2:
					out.append(cur)
				cur = PackedVector2Array()
			elif cur.is_empty() or cur[cur.size() - 1] != v:
				cur.append(v)
	if cur.size() >= 2:
		out.append(cur)
	if out.size() >= 2 and out[0][0] == out[out.size() - 1][out[out.size() - 1].size() - 1]:
		var last: PackedVector2Array = out.pop_back()
		last.append_array(out[0].slice(1))
		out[0] = last
	return out
