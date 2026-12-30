class_name HomeEditorSnap
extends RefCounted
## Pure snapping, wall-projection and picking math for the apartment furnishing editor.

const FLOOR_Y := 0.05
const GRID_STEP := 0.25
const WALL_MAGNET := 0.16
const WALL_MIN_Y := 0.3
const WALL_PAD := 0.015
## Edges or centres of neighbours closer than this pull the piece (metres).
const NEIGHBOR_SNAP := 0.12
## Usual centre heights of wall pieces: sill, mirror, eye level, above the door.
const WALL_HEIGHTS: Array[float] = [0.9, 1.2, 1.5, 1.8]
const HEIGHT_SNAP := 0.07


## Snaps a local floor position to the wall-aligned 0.25 m grid and magnet-snaps flush to walls.
## [param free] (Alt): only kept inside the room, no grid and no magnet.
static func snap_floor(
	local_pt: Vector3, def: Dictionary, rot: int, room_size: Vector2, grid_on: bool, free := false
) -> Vector3:
	var half := half_size(def, rot)
	if free:
		var mx := maxf(room_size.x * 0.5 - half.x, 0.0)
		var mz := maxf(room_size.y * 0.5 - half.y, 0.0)
		return Vector3(
			clampf(snappedf(local_pt.x, 0.01), -mx, mx),
			FLOOR_Y,
			clampf(snappedf(local_pt.z, 0.01), -mz, mz)
		)
	var step := GRID_STEP if grid_on else 0.05
	var x := _snap_axis(local_pt.x, half.x, room_size.x * 0.5, step)
	var z := _snap_axis(local_pt.z, half.y, room_size.y * 0.5, step)
	return Vector3(x, FLOOR_Y, z)


static func _snap_axis(val: float, half: float, room_half: float, step: float) -> float:
	var lo := -room_half + half
	var hi := room_half - half
	if lo >= hi:
		return 0.0
	if val <= lo + WALL_MAGNET:
		return lo
	if val >= hi - WALL_MAGNET:
		return hi
	var edge := snappedf((val - half) + room_half, step)
	return clampf(edge - room_half + half, lo, hi)


## Projects a local ray onto the 4 interior walls and picks the closest valid wall hit.
## Uses the actual cursor height `hit.y` on the wall (or [param fallback_y] if below floor).
## Returns `{pos: Vector3, rot: int, wand: String}` or `{}` if no wall is hit.
static func snap_wall(
	ray_o: Vector3,
	ray_d: Vector3,
	def: Dictionary,
	room_size: Vector2,
	room_h: float,
	fallback_y: float,
	grid_on: bool
) -> Dictionary:
	var rx := room_size.x * 0.5
	var rz := room_size.y * 0.5
	var walls: Array[Array] = [
		["-x", -rx, Vector3(1, 0, 0), 3],
		["+x", rx, Vector3(-1, 0, 0), 1],
		["-z", -rz, Vector3(0, 0, 1), 2],
		["+z", rz, Vector3(0, 0, -1), 0],
	]
	var w := float(def.get("breite", 0.8)) * 0.5
	var depth := float(def.get("tiefe", 0.05))
	var h := float(def.get("hoehe", 0.6))
	var gap := maxf(depth * 0.5 + WALL_PAD, 0.03)
	var best_t := INF
	var best := {}
	for spec: Array in walls:
		var tag: String = spec[0]
		var coord: float = spec[1]
		var nrm: Vector3 = spec[2]
		if ray_d.dot(nrm) >= -0.05:
			continue
		var denom := ray_d.x if tag.ends_with("x") else ray_d.z
		if absf(denom) < 0.0001:
			continue
		var t := (coord - (ray_o.x if tag.ends_with("x") else ray_o.z)) / denom
		if t <= 0.0 or t >= best_t:
			continue
		var hit := ray_o + ray_d * t
		var in_span := absf(hit.z) <= rz + 0.15 if tag.ends_with("x") else absf(hit.x) <= rx + 0.15
		if not in_span or hit.y < -0.5 or hit.y > room_h + 0.5:
			continue
		best_t = t
		var raw_y := hit.y - h * 0.5 if hit.y >= 0.0 and hit.y <= room_h else fallback_y
		var y := clampf(raw_y, WALL_MIN_Y, maxf(WALL_MIN_Y, room_h - h - 0.05))
		if grid_on:
			y = snappedf(y, 0.1)
		best = {
			"pos": _wall_pos(tag, coord, hit, rx, rz, w, gap, y, grid_on),
			"rot": int(spec[3]),
			"wand": tag
		}
	return best


static func _wall_pos(
	tag: String,
	coord: float,
	hit: Vector3,
	rx: float,
	rz: float,
	hw: float,
	gap: float,
	y: float,
	grid_on: bool
) -> Vector3:
	var step := 0.25 if grid_on else 0.05
	if tag.ends_with("x"):
		var s := 1.0 if tag == "-x" else -1.0
		var z := clampf(snappedf(hit.z, step), -rz + hw + 0.05, rz - hw - 0.05)
		return Vector3(coord + s * gap, y, z)
	var s := 1.0 if tag == "-z" else -1.0
	var x := clampf(snappedf(hit.x, step), -rx + hw + 0.05, rx - hw - 0.05)
	return Vector3(x, y, coord + s * gap)


## Picks the closest existing furniture piece intersected by the local ray; returns `uid` or `""`.
static func pick_piece(ray_o: Vector3, ray_d: Vector3, pieces: Array, defs: Dictionary) -> String:
	var best_uid := ""
	var best_d := INF
	for raw: Variant in pieces:
		if not raw is Dictionary:
			continue
		var p := raw as Dictionary
		var def: Dictionary = defs.get(str(p.get("teil", "")), {})
		var half := half_size(def, int(p.get("rot", 0)))
		var hx := maxf(half.x, 0.18)
		var hz := maxf(half.y, 0.18)
		var h := maxf(float(def.get("hoehe", 0.5)), 0.25)
		var lo := Vector3(float(p["x"]) - hx, HomeCeiling.low_end(def, p), float(p["z"]) - hz)
		var sz := Vector3(hx * 2.0, h, hz * 2.0)
		var hit: Variant = AABB(lo, sz).intersects_ray(ray_o, ray_d)
		if hit is Vector3:
			var d := ray_o.distance_squared_to(hit as Vector3)
			if d < best_d:
				best_d = d
				best_uid = str(p["uid"])
	return best_uid


static func half_size(def: Dictionary, rot: int) -> Vector2:
	var w := float(def.get("breite", 0.8))
	var d := float(def.get("tiefe", 0.8))
	return Vector2(d * 0.5, w * 0.5) if posmod(rot, 2) == 1 else Vector2(w * 0.5, d * 0.5)


## Pulls a floor position to edges and centres of neighbour footprints
## ([param others]: Rect2 in x/z). Returns `{pos: Vector3, guides: [[Vector3, Vector3], …]}`;
## a guide runs along the matched line over both footprints.
static func snap_neighbors(pos: Vector3, half: Vector2, others: Array[Rect2]) -> Dictionary:
	var guides: Array = []
	var bx := _best_axis(pos.x, half.x, others, true)
	var bz := _best_axis(pos.z, half.y, others, false)
	var out := pos
	if not bx.is_empty():
		out.x += float(bx["delta"])
	if not bz.is_empty():
		out.z += float(bz["delta"])
	var me := Rect2(out.x - half.x, out.z - half.y, half.x * 2.0, half.y * 2.0)
	if not bx.is_empty():
		var r := (bx["rect"] as Rect2).merge(me)
		var x := float(bx["line"])
		guides.append([Vector3(x, pos.y, r.position.y), Vector3(x, pos.y, r.end.y)])
	if not bz.is_empty():
		var r := (bz["rect"] as Rect2).merge(me)
		var z := float(bz["line"])
		guides.append([Vector3(r.position.x, pos.y, z), Vector3(r.end.x, pos.y, z)])
	return {"pos": out, "guides": guides}


## Closest match on one axis: my min/centre/max against their min/centre/max.
static func _best_axis(c: float, h: float, others: Array[Rect2], on_x: bool) -> Dictionary:
	var best := {}
	var best_d := NEIGHBOR_SNAP
	for r: Rect2 in others:
		var lo := r.position.x if on_x else r.position.y
		var hi := r.end.x if on_x else r.end.y
		for mine: float in [c - h, c, c + h]:
			for theirs: float in [lo, (lo + hi) * 0.5, hi]:
				var d := absf(theirs - mine)
				if d < best_d:
					best_d = d
					best = {"delta": theirs - mine, "line": theirs, "rect": r}
	return best


## Centre height of a wall piece pulled to [constant WALL_HEIGHTS] (y is its bottom).
static func snap_wall_height(y: float, height: float) -> float:
	var centre := y + height * 0.5
	for h: float in WALL_HEIGHTS:
		if absf(centre - h) < HEIGHT_SNAP:
			return h - height * 0.5
	return y


## Footprint of a placed piece in x/z.
static func footprint(p: Dictionary, def: Dictionary) -> Rect2:
	var half := half_size(def, int(p.get("rot", 0)))
	return Rect2(float(p["x"]) - half.x, float(p["z"]) - half.y, half.x * 2.0, half.y * 2.0)
