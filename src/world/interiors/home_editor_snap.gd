class_name HomeEditorSnap
extends RefCounted
## Pure snapping, wall-projection and picking math for the apartment furnishing editor.

const FLOOR_Y := 0.05
const GRID_STEP := 0.25
const WALL_MAGNET := 0.16
const WALL_MIN_Y := 0.3
const WALL_PAD := 0.015


## Snaps a local floor position to the wall-aligned 0.25 m grid and magnet-snaps flush to walls.
static func snap_floor(
	local_pt: Vector3, def: Dictionary, rot: int, room_size: Vector2, grid_on: bool
) -> Vector3:
	var half := half_size(def, rot)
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
		var lo := Vector3(float(p["x"]) - hx, float(p["y"]), float(p["z"]) - hz)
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
