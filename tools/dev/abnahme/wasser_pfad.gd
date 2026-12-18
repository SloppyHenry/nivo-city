class_name WasserPfad
extends RefCounted
## Test helper for [code]wasser_input_test.gd[/code]: finds a slope (steepest descent from
## a high cell) and a basin for a mountain lake on a generated [HeightField].


## Points (xz) from a high cell steeply down for at most [param steps] cells, every 10 cells.
static func downhill(f: HeightField, steps: int) -> Array:
	var best := Vector2i.ZERO
	var best_drop := 0.0
	for iz: int in range(4, f.rows - 4, 8):
		for ix: int in range(4, f.cols - 4, 8):
			var path := _descend(f, Vector2i(ix, iz), steps)
			var drop := f.heights[f.idx(ix, iz)] - f.heights[f.idx(path[-1].x, path[-1].y)]
			if drop > best_drop and path.size() > 30:
				best_drop = drop
				best = Vector2i(ix, iz)
	var cells := _descend(f, best, steps)
	var out: Array = []
	for i: int in range(0, cells.size(), 10):
		out.append(f.center_of(cells[i].x, cells[i].y))
	if (cells.size() - 1) % 10 != 0:
		out.append(f.center_of(cells[-1].x, cells[-1].y))
	return out


static func _descend(f: HeightField, c: Vector2i, steps: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = [c]
	for i: int in steps:
		var low := c
		for d: Vector2i in [
			Vector2i(1, 0),
			Vector2i(-1, 0),
			Vector2i(0, 1),
			Vector2i(0, -1),
			Vector2i(1, 1),
			Vector2i(-1, 1),
			Vector2i(1, -1),
			Vector2i(-1, -1)
		]:
			var n := c + d
			if n.x < 2 or n.y < 2 or n.x >= f.cols - 2 or n.y >= f.rows - 2:
				continue
			if f.heights[f.idx(n.x, n.y)] < f.heights[f.idx(low.x, low.y)]:
				low = n
		if low == c:
			break
		c = low
		out.append(c)
	return out


## Highest local minimum where a lake of [param rise] m holds at least 20 cells; INF if none.
static func basin(f: HeightField, rise: float) -> Vector2:
	var best := Vector2.INF
	var best_h := 10.0
	for iz: int in range(2, f.rows - 2):
		for ix: int in range(2, f.cols - 2):
			var h := f.heights[f.idx(ix, iz)]
			if h <= best_h or not _is_min(f, ix, iz):
				continue
			var p := f.center_of(ix, iz)
			var fill := WaterBed.lake(f, p, h + rise)
			if (fill["zellen"] as PackedInt32Array).size() >= 20:
				best = p
				best_h = h
	return best


## A high, fairly flat spot for digging a lake (fallback).
static func high_flat(f: HeightField) -> Vector2:
	var best := f.area().get_center()
	var score := -INF
	for iz: int in range(8, f.rows - 8, 4):
		for ix: int in range(8, f.cols - 8, 4):
			var h := f.heights[f.idx(ix, iz)]
			var rough := (
				absf(h - f.heights[f.idx(ix + 4, iz)]) + absf(h - f.heights[f.idx(ix, iz + 4)])
			)
			if h - rough * 4.0 > score:
				score = h - rough * 4.0
				best = f.center_of(ix, iz)
	return best


static func _is_min(f: HeightField, ix: int, iz: int) -> bool:
	var h := f.heights[f.idx(ix, iz)]
	for dz: int in range(-1, 2):
		for dx: int in range(-1, 2):
			if (dx != 0 or dz != 0) and f.heights[f.idx(ix + dx, iz + dz)] < h:
				return false
	return true


## Camera [param cam] [param above] m over the terrain at [param p], aimed so that [param p]
## (not the point at y = 0 below it) is in the middle of the picture.
static func look(cam: Variant, f: HeightField, p: Vector2, above: float) -> void:
	var y := f.height_at(p.x, p.y)
	var pitch := deg_to_rad(-float(cam.rotation_degrees.x))
	var back: Vector2 = cam.view_dir(Vector2(0.0, y / tan(pitch)))
	cam.call("jump_to", p - back, minf(y + above, 900.0))


## Places where a street of [param plan] crosses river [param r]: one line each with the street
## height, water level, carved bed and natural ground there.
static func crossings(f: HeightField, plan: Variant, r: PackedFloat32Array) -> Array[String]:
	var out: Array[String] = []
	for road: Variant in plan.roads:
		var pts: Array = road.points
		for j: int in pts.size() - 1:
			var a := Vector2(pts[j].x, pts[j].z)
			var b := Vector2(pts[j + 1].x, pts[j + 1].z)
			for i: int in range(WaterSet.STRIDE, r.size(), WaterSet.STRIDE):
				var c := Vector2(r[i - WaterSet.STRIDE], r[i - WaterSet.STRIDE + 1])
				var hit: Variant = Geometry2D.segment_intersects_segment(
					a, b, c, Vector2(r[i], r[i + 1])
				)
				if hit == null:
					continue
				var p: Vector2 = hit
				var t := a.distance_to(p) / maxf(a.distance_to(b), 0.001)
				out.append(
					(
						"x=%.0f z=%.0f strasse=%.2f spiegel=%.2f sohle=%.2f gelaende=%.2f"
						% [
							p.x,
							p.y,
							lerpf(pts[j].y, pts[j + 1].y, t),
							f.water_height_at(p.x, p.y),
							f.bed_height_at(p.x, p.y),
							f.height_at(p.x, p.y)
						]
					)
				)
	return out
