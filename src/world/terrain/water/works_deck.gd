class_name WorksDeck
extends RefCounted
## Deck plate behind shore walls, quays and basin edges. The fine terrain mesh stays dredged in
## the grid cells a wall line crosses (Rust `shape::cut_band`), so the rise to the land lies
## behind the wall; this strip in terrain colours closes that hollow at the height of the land.
## Display only: heights for houses and roads do not see it.

## Land behind a wall lies this far under the crest (Rust `shape::TOP_GAP`).
const TOP_GAP := 0.1
## The plate sits this much over the flat land so the two do not flicker.
const LIFT := 0.02


## Width of the plate from the wall line landwards for the mesh of [param f]: the dredged band
## (one cell diagonal) plus the cell that rises behind it.
static func width(f: HeightField) -> float:
	return 2.0 * cut(f) + 0.2


## Band the mesh keeps dredged behind the line and beyond its free ends (Rust `cut_band`).
static func cut(f: HeightField) -> float:
	return sqrt(2.0) * f.cell / WaterBed.RIVER_SUB


## Plate along the closed edges of wall, quay or basin [param w]; mitred in kinks, cut square
## at free ends. Empty for dams.
static func build(w: Dictionary, f: HeightField) -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if str(w["art"]) == "staumauer":
		return st
	var pts: PackedVector2Array = w["punkte"]
	var closed := str(w["art"]) == "becken"
	var segs := pts.size() if closed else pts.size() - 1
	var shut := func(i: int) -> bool:
		if not closed and (i < 0 or i >= segs):
			return false
		var j := posmod(i, segs)
		var open: PackedByteArray = w.get("offen", PackedByteArray())
		return not (j < open.size() and open[j])
	var y := float(w["krone"]) - TOP_GAP + LIFT - TerrainMesh.SINK
	var wide := width(f)
	for i: int in segs:
		if not shut.call(i):
			continue
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		var n := _land(w, pts, i)
		var oa := _miter(n, _land(w, pts, i - 1), shut.call(i - 1)) * wide
		var ob := _miter(n, _land(w, pts, i + 1), shut.call(i + 1)) * wide
		# Free ends: the mesh stays dredged one cell diagonal beyond them, the plate covers it.
		var d := (b - a).normalized() * cut(f)
		a -= Vector2.ZERO if shut.call(i - 1) else d
		b += Vector2.ZERO if shut.call(i + 1) else d
		var mid := (a + b) * 0.5 + n * wide * 0.5
		var c := TerrainTileMesher._color(_soil(f, mid), false, y, Vector3.UP)
		st.set_color(c)
		st.set_normal(Vector3.UP)
		for p: Vector2 in [a, b, b + ob, a, b + ob, a + oa]:
			st.add_vertex(Vector3(p.x, y, p.y))
	return st


## Land direction of edge [param i] of [param w] (wrapped for basins).
static func _land(w: Dictionary, pts: PackedVector2Array, i: int) -> Vector2:
	var j := posmod(i, pts.size())
	var a := pts[j]
	var b := pts[(j + 1) % pts.size()]
	return -WorksMesh.water_dir(w, a, b)


## Offset direction at a corner: mitred between [param n] and the neighbour's [param m] if the
## neighbour edge has a wall too, else straight along [param n].
static func _miter(n: Vector2, m: Vector2, joined: bool) -> Vector2:
	if not joined:
		return n
	var h := (n + m).normalized()
	var c := h.dot(n)
	return n if c < 0.2 else h / c


static func _soil(f: HeightField, p: Vector2) -> int:
	var c := f.cell_of(p.x, p.y)
	return f.soil[f.idx(c.x, c.y)]
