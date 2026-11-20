class_name PoissonDisk
extends RefCounted
## Bridson-Poisson-Disk-Stichproben im Polygon (reine Logik, keine Nodes).

## Obergrenze der Punkte vor der Auswahl (Schutz bei riesigen Flächen).
const HARD_CAP := 20000

const K_ATTEMPTS: int = 30


## Bridson-Poisson-Disk im Bounding-Rect des Polygons. Nur Punkte innerhalb
## des Polygons, paarweiser Abstand >= [param min_dist], höchstens
## [param max_count] Punkte. Deterministisch bei gleichem Seed des [param rng].
static func sample(
	poly: PackedVector2Array, min_dist: float, max_count: int, rng: RandomNumberGenerator
) -> PackedVector2Array:
	var result := PackedVector2Array()
	if poly.size() < 3:
		return result
	if max_count <= 0:
		return result
	var md := min_dist
	if md <= 0.0:
		md = 0.0001
	var min_x := poly[0].x
	var max_x := poly[0].x
	var min_y := poly[0].y
	var max_y := poly[0].y
	for p: Vector2 in poly:
		min_x = minf(min_x, p.x)
		max_x = maxf(max_x, p.x)
		min_y = minf(min_y, p.y)
		max_y = maxf(max_y, p.y)
	var cell_size := md / sqrt(2.0)
	if cell_size <= 0.0:
		cell_size = 1.0
	var grid: Dictionary = {}
	var active: Array[int] = []
	var start: Variant = _find_start(poly, min_x, max_x, min_y, max_y, rng)
	if start == null:
		return result
	result.append(start as Vector2)
	active.append(0)
	var sc := Vector2i(
		floori((start as Vector2).x / cell_size), floori((start as Vector2).y / cell_size)
	)
	grid[sc] = 0
	while not active.is_empty() and result.size() < HARD_CAP:
		var ai := rng.randi_range(0, active.size() - 1)
		var pi := active[ai]
		var pt := result[pi]
		var accepted := false
		for _a in K_ATTEMPTS:
			var angle := rng.randf_range(0.0, TAU)
			var radius := rng.randf_range(md, 2.0 * md)
			var cand := pt + Vector2(cos(angle), sin(angle)) * radius
			if not Geometry2D.is_point_in_polygon(cand, poly):
				continue
			var cx := floori(cand.x / cell_size)
			var cy := floori(cand.y / cell_size)
			var ok := true
			for gx in range(cx - 2, cx + 3):
				for gy in range(cy - 2, cy + 3):
					var key := Vector2i(gx, gy)
					if grid.has(key):
						var oi: int = grid[key]
						if result[oi].distance_to(cand) < md:
							ok = false
							break
				if not ok:
					break
			if ok:
				var ni := result.size()
				result.append(cand)
				active.append(ni)
				grid[Vector2i(cx, cy)] = ni
				accepted = true
				break
		if not accepted:
			active.remove_at(ai)
	return pick(result, max_count, rng)


## Zufällige Auswahl von höchstens [param count] Punkten (gleichmäßig über die
## Fläche verteilt statt um den Startpunkt geballt).
static func pick(
	points: PackedVector2Array, count: int, rng: RandomNumberGenerator
) -> PackedVector2Array:
	if points.size() <= count:
		return points
	var out := points.duplicate()
	for i: int in range(out.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t := out[i]
		out[i] = out[j]
		out[j] = t
	out.resize(count)
	return out


## Sucht einen zufälligen Startpunkt im Polygon (bis 50 Versuche).
static func _find_start(
	poly: PackedVector2Array,
	min_x: float,
	max_x: float,
	min_y: float,
	max_y: float,
	rng: RandomNumberGenerator
) -> Variant:
	for _i in 50:
		var cand := Vector2(rng.randf_range(min_x, max_x), rng.randf_range(min_y, max_y))
		if Geometry2D.is_point_in_polygon(cand, poly):
			return cand
	return null


## Punkte alle [param step] Meter entlang der Polylinie; jeweils links und
## rechts um [param side_offset] seitlich versetzt (bei 0 nur auf der Linie).
static func along_line(
	line: PackedVector2Array, step: float, side_offset: float
) -> PackedVector2Array:
	var result := PackedVector2Array()
	if line.size() < 2:
		return result
	if step <= 0.0:
		return result
	var seg_lens: Array[float] = []
	var total := 0.0
	for i in line.size() - 1:
		var l := line[i].distance_to(line[i + 1])
		seg_lens.append(l)
		total += l
	var positions: Array[float] = []
	var d := 0.0
	while d <= total + 1e-6:
		positions.append(d)
		d += step
	if positions.is_empty() or absf(positions[positions.size() - 1] - total) > 1e-6:
		positions.append(total)
	for pos in positions:
		var acc := 0.0
		var si := 0
		for i in seg_lens.size():
			if pos <= acc + seg_lens[i] + 1e-6:
				si = i
				break
			acc += seg_lens[i]
		if si >= seg_lens.size():
			si = seg_lens.size() - 1
		var sl := seg_lens[si]
		var t := 0.0
		if sl > 1e-9:
			t = clampf((pos - acc) / sl, 0.0, 1.0)
		var base := line[si].lerp(line[si + 1], t)
		var tangent := line[si + 1] - line[si]
		if tangent.length() < 1e-9:
			tangent = Vector2.RIGHT
		else:
			tangent = tangent.normalized()
		var normal := Vector2(-tangent.y, tangent.x)
		if side_offset == 0.0:
			result.append(base)
		else:
			result.append(base + normal * side_offset)
			result.append(base - normal * side_offset)
	return result
