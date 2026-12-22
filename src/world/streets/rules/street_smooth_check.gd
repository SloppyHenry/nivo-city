class_name StreetSmoothCheck
extends RefCounted
## Measures how smooth the curb lines run and whether the sidewalk keeps its width:
##   "knick":  turn of the curb line at one vertex (degrees), limit [constant MAX_TURN_DEG],
##   "ecke":   turn of the curb line within [constant WINDOW] m (degrees): tight corners,
##   "schmal": sidewalk missing outside the curb, measured at right angles to the curb,
##   "breit":  paving further from every curb than the sidewalk is wide.
## Each measure: {"max", "count", "samples", "spots": Array[Vector3] (x, value, z)}.
## Curb lines are the ribbon edges and the junction outlines between two arms. Between arms
## with different sidewalks every width from the narrower to the wider one is right.

const MAX_TURN_DEG := 8.0
## Largest turn within [constant WINDOW] m (30° = radius of about 1.9 m).
const MAX_CORNER_DEG := 32.0
const WINDOW := 1.0
## Tolerance of the sidewalk width (m).
const WIDTH_TOL := 0.1
## Spacing of the width samples along the curb (m).
const STEP := 1.0
const CELL := 8.0
const SPOTS := 60

## Curb lines: {"pts": PackedVector2Array, "out": +1/-1 (sidewalk left/right), "w0", "w1"}.
var lines: Array[Dictionary] = []
var res := {}
var _tris := {}


static func run(graph: StreetGraph, meshes: StreetMesher.MeshSet) -> Dictionary:
	var c := StreetSmoothCheck.new()
	for key: String in ["knick", "ecke", "schmal", "breit"]:
		c.res[key] = {"max": 0.0, "count": 0, "samples": 0, "spots": []}
	var was := StreetSweep.begin(graph, StreetSweep.wanted())
	c._ribbon_lines(graph)
	c._junction_lines(graph)
	StreetSweep.finish(graph, was)
	c._index(meshes.sidewalk)
	c._index(meshes.curb)
	for line: Dictionary in c.lines:
		c._turns(line)
		c._widths(line)
	return c.res


## One line of text: "name=max (count of samples)" per measure.
static func text(r: Dictionary) -> String:
	var parts: PackedStringArray = []
	for key: String in r:
		var m: Dictionary = r[key]
		parts.append("%s=%.2f (%d/%d)" % [key, m["max"], m["count"], m["samples"]])
	return " ".join(parts)


func _ribbon_lines(graph: StreetGraph) -> void:
	var jd := StreetJunction.junction_data(graph)
	var gone := StreetSweep.no_ribbon(graph)
	for i: int in graph.edges.size():
		var e := graph.edges[i]
		var s0 := StreetMesher._cut(jd, "pull_sw", e.a, i)
		var s1 := StreetMesher.path_length(e.points) - StreetMesher._cut(jd, "pull_sw", e.b, i)
		if gone.has(i) or s1 - s0 < 0.1:
			continue
		var fr := StreetMesher.frames(e.points, s0, s1)
		for side: float in [1.0, -1.0]:
			var pts := PackedVector2Array()
			for f: Array in fr:
				var off: Vector2 = f[1] * side * StreetGraph.road_half(e.cls)
				pts.append(Vector2(f[0].x, f[0].z) + off)
			var w := StreetGraph.SIDEWALK_WIDTH[e.cls]
			lines.append({"pts": pts, "out": side, "w0": w, "w1": w})


func _junction_lines(graph: StreetGraph) -> void:
	var jd := StreetJunction.junction_data(graph)
	for cl: StreetJunction.Cluster in StreetJunction.clusters(graph):
		var mouths := StreetJunctionMesh.mouths_of(graph, cl, jd)
		for poly: PackedVector2Array in StreetJunctionMesh._untangled(cl.asphalt):
			var ring := StreetJunctionMesh.outline(poly, mouths)
			var tags := StreetJunctionMesh._snap(ring, mouths)
			var out := -1.0 if StreetJunctionChain.area_signed(ring) > 0.0 else 1.0
			for chain: PackedInt32Array in StreetJunctionMesh._chains(ring, tags):
				lines.append(_chain_line(ring, tags, mouths, chain, out))


static func _chain_line(
	ring: PackedVector2Array,
	tags: PackedInt32Array,
	mouths: Array,
	chain: PackedInt32Array,
	out: float
) -> Dictionary:
	var pts := PackedVector2Array()
	for j: int in chain:
		pts.append(ring[j])
	var line := {"pts": pts, "out": out, "w0": -1.0, "w1": -1.0}
	for end: int in 2:
		var t := tags[chain[0]] if end == 0 else tags[chain[chain.size() - 1]]
		if t < 0:
			continue
		var m: StreetJunctionMesh.Mouth = mouths[t / 2]
		var n: Vector2 = m.na if t % 2 == 0 else m.nb
		line["w%d" % end] = StreetGraph.SIDEWALK_WIDTH[m.cls]
		line["d%d" % end] = Vector2(n.y, -n.x) * out
	return line


## Triangles of [param surf] by grid cell.
func _index(surf: StreetMesher.Surface) -> void:
	for t: int in range(0, surf.indices.size(), 3):
		var tri := PackedVector2Array()
		for k: int in 3:
			var v := surf.verts[surf.indices[t + k]]
			tri.append(Vector2(v.x, v.z))
		if absf((tri[1] - tri[0]).cross(tri[2] - tri[0])) < 1e-6:
			continue
		var lo := (tri[0].min(tri[1]).min(tri[2]) / CELL).floor()
		var hi := (tri[0].max(tri[1]).max(tri[2]) / CELL).floor()
		for x: int in range(int(lo.x), int(hi.x) + 1):
			for y: int in range(int(lo.y), int(hi.y) + 1):
				var key := Vector2i(x, y)
				if not _tris.has(key):
					_tris[key] = []
				_tris[key].append(tri)


func _paved(p: Vector2) -> bool:
	for tri: PackedVector2Array in _tris.get(Vector2i((p / CELL).floor()), []):
		if Geometry2D.point_is_inside_triangle(p, tri[0], tri[1], tri[2]):
			return true
	return false


func _turns(line: Dictionary) -> void:
	var pts: PackedVector2Array = line["pts"]
	var dirs := PackedVector2Array()
	var at := PackedVector2Array()
	if line.has("d0"):
		dirs.append(line["d0"])
	for k: int in range(1, pts.size()):
		if pts[k].distance_to(pts[k - 1]) > 0.01:
			at.append(pts[k - 1])
			dirs.append((pts[k] - pts[k - 1]).normalized())
	if line.has("d1"):
		at.append(pts[pts.size() - 1])
		dirs.append(line["d1"])
	if not line.has("d0") and not at.is_empty():
		at.remove_at(0)
	for k: int in range(1, dirs.size()):
		var deg := absf(rad_to_deg(dirs[k - 1].angle_to(dirs[k])))
		_note("knick", deg, MAX_TURN_DEG, at[k - 1])
		var j := k
		while j > 1 and at[j - 2].distance_to(at[k - 1]) < WINDOW:
			j -= 1
		_note("ecke", absf(rad_to_deg(dirs[j - 1].angle_to(dirs[k]))), MAX_CORNER_DEG, at[k - 1])


func _widths(line: Dictionary) -> void:
	var w0: float = line["w0"]
	var w1: float = line["w1"]
	var lo := minf(w0, w1)
	var hi := maxf(w0, w1)
	if hi <= 0.0 or lo < 0.0:
		return
	var pts: PackedVector2Array = line["pts"]
	for k: int in range(1, pts.size()):
		var d := pts[k] - pts[k - 1]
		var n := Vector2(-d.y, d.x).normalized() * float(line["out"])
		var parts := ceili(d.length() / STEP)
		for q: int in parts:
			var p := pts[k - 1] + d * ((q + 0.5) / parts)
			var w := 0.03  # never exactly on a seam between two triangles
			while w < lo and (_paved(p + n * w) or _paved(p + n * (w + 0.017) + d * 1e-3)):
				w += 0.1
			_note("schmal", maxf(0.0, lo - w), WIDTH_TOL, p)
			var over := 0.0
			for extra: float in [0.25, 0.5, 1.0, 2.0]:
				var far := p + n * (hi + extra)
				if not _paved(far) or _curb_distance(far, pts) < hi + extra - 0.05:
					break
				over = extra
			_note("breit", over, WIDTH_TOL, p)


static func _curb_distance(p: Vector2, pts: PackedVector2Array) -> float:
	var best := INF
	for k: int in range(1, pts.size()):
		var q := Geometry2D.get_closest_point_to_segment(p, pts[k - 1], pts[k])
		best = minf(best, p.distance_to(q))
	return best


func _note(key: String, value: float, limit: float, at: Vector2) -> void:
	var m: Dictionary = res[key]
	m["samples"] += 1
	m["max"] = maxf(m["max"], value)
	if value <= limit:
		return
	m["count"] += 1
	var spots: Array = m["spots"]
	spots.append(Vector3(at.x, value, at.y))
	spots.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.y > b.y)
	if spots.size() > SPOTS:
		spots.pop_back()
