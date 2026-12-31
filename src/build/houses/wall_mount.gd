class_name WallMount
extends RefCounted
## Signs and signals for house walls ([constant PropModels.WALL]) in build mode: they snap to the
## nearest wall of the model, face away from the house and hang at a height that key R changes. Pure.

## Up to here from the pointer a wall is found (m).
const REACH := 8.0
## Gap to the wall (m), so sign and wall do not flicker.
const GAP := 0.03
const MIN_HEIGHT := 1.0
const MAX_HEIGHT := 30.0
const STEP := 1.0
const FINE_STEP := 0.25
## Video boards ([ScreenBoards]) climb higher, in larger steps.
const BOARD_MAX_HEIGHT := 120.0
const BOARD_STEP := 4.0
## A house up to this far behind a sign carries it (m).
const BEHIND := 1.5
const BEHIND_STEPS := 5
## So uneven may a wall be behind a sign (m).
const EVEN := 0.3
## Height between two probes for the wall (m).
const PROBE := 0.2
## Roofs are looked for from this height down (m).
const SKY := 500.0

## Surfaces of the house models, by key.
static var _solids: Dictionary[String, TriangleMesh] = {}


static func applies(key: String) -> bool:
	return PropModels.wall_height(key) > 0.0


## The next height above [param now] (NAN = the usual one of [param key]); starts again at the bottom.
static func next_height(key: String, now: float, fine: bool) -> float:
	var h := PropModels.wall_height(key) if is_nan(now) else now
	var board := ScreenBoards.is_board(key)
	h += (STEP if board else FINE_STEP) if fine else (BOARD_STEP if board else STEP)
	return MIN_HEIGHT if h > (BOARD_MAX_HEIGHT if board else MAX_HEIGHT) else h


## Label next to the pointer: name and height.
static func text(key: String, height: float) -> String:
	var y := PropModels.wall_height(key) if is_nan(height) else height
	return "%s · %s m hoch (R)" % [GreeneryCatalog.label_of(key), ("%.2f" % y).replace(".", ",")]


## The sign as a ghost at the placement [param s] of [method place].
static func show(preview: HousePreview, key: String, s: Dictionary) -> void:
	preview.show_ghost(key, s["pos"], s["rot"], s["ok"], s["y"])


## Placement for pointer [param p] at [param houses]: {"pos", "rot" (degrees), "y", "ok"}.
## [param free] hangs it where the pointer is, turned by [param turn] (key R).
static func place(
	key: String,
	p: Vector2,
	houses: Array[GlbPlacement],
	height: float,
	free: bool,
	turn: float = 0.0
) -> Dictionary:
	var y := PropModels.wall_height(key) if is_nan(height) else height
	var out := {"pos": p, "rot": 0.0 if is_nan(turn) else turn, "y": y, "ok": free}
	if free:
		return out
	var size := _size(key)
	var best := REACH
	for h: GlbPlacement in houses:
		var solid := _solid(h.group + "/" + h.model)
		if solid == null or not GlbPlacement.bounds(h.footprint).grow(REACH).has_point(p):
			continue
		for i: int in h.footprint.size():
			var a := h.footprint[i]
			var b := h.footprint[(i + 1) % h.footprint.size()]
			var wide := size.x if ScreenBoards.is_board(key) else 0.1  # a board fits on its wall
			if a.distance_to(b) < wide:
				continue
			var n := _outward(a, b, h.footprint)
			var at := _along(p, a, b, size.x * 0.5)
			at -= (
				n
				* _depth(h, solid, at, n, Rect2(-size.x * 0.4, y + 0.1, size.x * 0.8, size.y - 0.2))
			)
			if at.is_finite() and at.distance_to(p) < best:
				best = at.distance_to(p)
				out["pos"] = at + n * GAP
				out["rot"] = rad_to_deg(atan2(-n.x, -n.y))
				out["ok"] = true
	return out


## Placement of a board on the roof below pointer [param p]: like [method place]. Its front looks
## over the nearest edge of the house; [param turn] (key R) turns it otherwise.
static func on_top(p: Vector2, houses: Array[GlbPlacement], turn: float) -> Dictionary:
	var out := {"pos": p, "rot": 0.0 if is_nan(turn) else turn, "y": 0.0, "ok": false}
	for h: GlbPlacement in houses:
		var solid := _solid(h.group + "/" + h.model)
		if solid == null or not Geometry2D.is_point_in_polygon(p, h.footprint):
			continue
		var back := h.transform.affine_inverse()
		var from := Vector3(p.x, h.transform.origin.y + SKY, p.y)
		var hit := solid.intersect_ray(back * from, back.basis * Vector3.DOWN)
		if hit.is_empty():
			continue
		out["y"] = snappedf(
			SKY - from.distance_to(h.transform * (hit["position"] as Vector3)), 0.01
		)
		out["ok"] = true
		if is_nan(turn):
			var n := _nearest_side(p, h.footprint)
			out["rot"] = rad_to_deg(atan2(-n.x, -n.y))
		break
	return out


## Outward direction of the edge of [param poly] closest to [param p].
static func _nearest_side(p: Vector2, poly: PackedVector2Array) -> Vector2:
	var best := INF
	var out := Vector2.UP
	for i: int in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
		if a.distance_to(b) > 0.1 and d < best:
			best = d
			out = _outward(a, b, poly)
	return out


## Indices of the wall signs in [param objects] that hang on the house with [param footprint]:
## it is right behind them (a ledge may stick out beyond the footprint).
static func on_house(objects: Array[Dictionary], footprint: PackedVector2Array) -> Array[int]:
	var out: Array[int] = []
	for i: int in objects.size():
		var key := str(objects[i]["key"])
		if not applies(key) and not ScreenBoards.on_roof(key):
			continue
		var at := GreeneryGenerator.to_transform(objects[i])
		for step: int in BEHIND_STEPS + 1:
			var q := at.origin + at.basis.z.normalized() * BEHIND * step / BEHIND_STEPS
			if Geometry2D.is_point_in_polygon(Vector2(q.x, q.z), footprint):
				out.append(i)
				break
	return out


## The point of the wall a–b next to [param p], so far from the corners that the sign fits.
static func _along(p: Vector2, a: Vector2, b: Vector2, half: float) -> Vector2:
	var length := a.distance_to(b)
	var dir := (b - a) / length
	var edge := minf(half, length * 0.5)
	return a + dir * clampf((p - a).dot(dir), edge, length - edge)


static func _outward(a: Vector2, b: Vector2, poly: PackedVector2Array) -> Vector2:
	var n := (b - a).normalized().orthogonal()
	return -n if Geometry2D.is_point_in_polygon((a + b) * 0.5 + n * 0.05, poly) else n


## Width and height of the sign [param key] (m).
static func _size(key: String) -> Vector2:
	var box := BuildingAssets.near_mesh(key).get_aabb()
	return Vector2(box.size.x, box.size.y)


## How far behind [param at] (on the footprint of [param h]) its wall is, INF without one: a plot
## may include a yard. [param area] is the sign seen from the front (x along the wall, y up). What
## sticks out most counts (a ledge), but not a single mast.
static func _depth(
	h: GlbPlacement, solid: TriangleMesh, at: Vector2, n: Vector2, area: Rect2
) -> float:
	var back := h.transform.affine_inverse()
	var dir := (back.basis * Vector3(-n.x, 0.0, -n.y)).normalized()
	var hits: Array[Vector2] = []  # depth, column
	var rows := maxi(2, ceili(area.size.y / PROBE))
	for u: float in [0.0, 0.5, 1.0]:
		for row: int in rows + 1:
			var c := area.position + area.size * Vector2(u, float(row) / rows)
			var q := at + n + n.orthogonal() * c.x
			var from := Vector3(q.x, h.transform.origin.y + c.y, q.y)
			var hit := solid.intersect_ray(back * from, dir)
			if not hit.is_empty():
				var depth := (h.transform * (hit["position"] as Vector3)).distance_to(from) - 1.0
				hits.append(Vector2(depth, u))
	hits.sort()
	return _support(hits)


## The smallest depth at which [param hits] (sorted) carry a sign: in two columns or more.
static func _support(hits: Array[Vector2]) -> float:
	for i: int in hits.size():
		for k: int in range(i + 1, hits.size()):
			if hits[k].x - hits[i].x > EVEN:
				break
			if hits[k].y != hits[i].y:
				return hits[i].x
	return INF


static func _solid(key: String) -> TriangleMesh:
	if not _solids.has(key):
		var mesh := BuildingAssets.near_mesh(key)
		_solids[key] = mesh.generate_triangle_mesh() if mesh != null else null
	return _solids[key]
