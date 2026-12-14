extends SceneTree
## Debug contact sheet: junctions at many angles (T, Y, X, mixed classes),
## asphalt/curb/sidewalk triangles as PNG to `.tmp/shots/junction_angles.png`.
## Holes (neither asphalt nor curb nor sidewalk) inside the expected street
## band are painted red, double coverage magenta.

const TILE := 200
const SCALE := 2.5  # px per m
const OUT := ".tmp/shots/junction_angles.png"

const C := StreetGraph.Class


func _cases() -> Array:
	var out: Array = []
	# 3 arms: straight road + branch at angle a
	for a: float in [20.0, 30.0, 45.0, 60.0, 75.0, 90.0, 110.0, 135.0]:
		out.append([[0.0, C.COLLECTOR], [180.0, C.COLLECTOR], [a, C.GRID]])
	# Y: three arms
	for a: float in [25.0, 40.0, 60.0]:
		out.append([[0.0, C.COLLECTOR], [180.0 - a, C.GRID], [180.0 + a, C.GRID]])
	# X: two straight roads at angle a
	for a: float in [30.0, 50.0, 70.0, 90.0]:
		out.append([[0.0, C.MAIN], [180.0, C.MAIN], [a, C.GRID], [a + 180.0, C.GRID]])
	# Knick with mixed classes
	for a: float in [100.0, 140.0, 160.0]:
		out.append([[0.0, C.COLLECTOR], [a, C.GRID]])
	# Unequal 4-arm
	out.append([[10.0, C.MAIN], [80.0, C.GRID], [170.0, C.COLLECTOR], [300.0, C.GRID]])
	return out


func _initialize() -> void:
	var cases := _cases()
	var cols := 6
	var rows := ceili(cases.size() / float(cols))
	var img := Image.create(cols * TILE, rows * TILE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.08, 0.08, 0.12))
	var report := []
	for idx: int in cases.size():
		var polys: Array = []
		for arm: Array in cases[idx]:
			var d := Vector2.from_angle(deg_to_rad(arm[0])) * 70.0
			polys.append({"cls": arm[1], "points": [Vector3.ZERO, Vector3(d.x, 0, d.y)]})
		var graph := StreetGraph.build_from_polys(polys)
		var meshes := StreetMesher.build(graph, StreetPlanData.new())
		var ox := (idx % cols) * TILE
		var oy := (idx / cols) * TILE
		var stats := _paint(img, ox, oy, meshes, graph)
		report.append("%d %s holes=%d double=%d" % [idx, str(cases[idx]), stats[0], stats[1]])
	DirAccess.make_dir_recursive_absolute(".tmp/shots")
	img.save_png(OUT)
	for r: String in report:
		printerr(r)
	quit()


func _paint(img: Image, ox: int, oy: int, m: StreetMesher.MeshSet, graph: StreetGraph) -> Array:
	var holes := 0
	var dbl := 0
	var surfs := [
		[m.asphalt, Color(0.25, 0.25, 0.3)],
		[m.curb, Color(0.9, 0.9, 0.9)],
		[m.sidewalk, Color(0.45, 0.6, 0.8)]
	]
	for py in TILE:
		for px in TILE:
			var p := Vector2((px - TILE / 2 + 0.5) / SCALE, (py - TILE / 2 + 0.5) / SCALE)
			var hit := 0
			var col := Color(0, 0, 0, 0)
			for s: Array in surfs:
				var k := _count(s[0], p)
				hit += k
				if k > 0:
					col = s[1]
			var inside := _in_band(graph, p)
			if hit > 1:
				col = Color(1, 0, 1)
				dbl += 1
			elif hit == 0 and inside:
				col = Color(1, 0, 0)
				holes += 1
				if holes % 60 == 1:
					printerr("  hole at ", p)
			if col.a > 0:
				img.set_pixel(ox + px, oy + py, col)
	return [holes, dbl]


## Point within band_half of an edge (minus 0.3 m slack) and away from the corner fill.
func _in_band(graph: StreetGraph, p: Vector2) -> bool:
	for e: StreetGraph.Edge in graph.edges:
		var a := Vector2(e.points[0].x, e.points[0].z)
		var b := Vector2(e.points[-1].x, e.points[-1].z)
		var seg := b - a
		var t := (p - a).dot(seg) / seg.length_squared()
		if t < 0.0 or t > 1.0:
			continue
		if p.distance_to(a + seg * t) < StreetGraph.band_half(e.cls) - 0.3:
			return true
	return false


func _count(s: StreetMesher.Surface, p: Vector2) -> int:
	var n := 0
	for t in range(0, s.indices.size(), 3):
		var a := Vector2(s.verts[s.indices[t]].x, s.verts[s.indices[t]].z)
		var b := Vector2(s.verts[s.indices[t + 1]].x, s.verts[s.indices[t + 1]].z)
		var c := Vector2(s.verts[s.indices[t + 2]].x, s.verts[s.indices[t + 2]].z)
		if Geometry2D.point_is_inside_triangle(p, a, b, c):
			n += 1
	return n
