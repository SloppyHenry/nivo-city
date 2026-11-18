class_name StreetMesher
extends RefCounted
## Reine Mesh-Geometrie des Straßennetzes (S2.1): Asphalt-Ribbons entlang der
## Kanten (Klassenbreite), Kreuzungs-Polygone (Vereinigung der Abzugsrechtecke
## der Arme), Wendehammer-Scheiben (r = 11 m), Gehweg- und Kantstein-Bänder
## entlang der Kante, wo die Klasse einen Gehweg hat (Kantstein am
## Fahrbahnrand, auf der Gehwegseite). Vertex-y aus den
## Kantenpunkten. Keine Nodes.

## Höhenversatz der Bänder über dem Kanten-y.
const Y_OFFSET := 0.05
const SIDEWALK_LIFT := 0.08
const CURB_LIFT := 0.13
## Scheibenradius am Wendehammer in m.
const CUL_RADIUS := 11.0
## Breite des Kantensteins in m.
const CURB_WIDTH := 0.3


## Eine Dreieckfläche mit Welt-UV (uv = xz).
class Surface:
	extends RefCounted
	var verts: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var indices: PackedInt32Array = PackedInt32Array()
	var tris: int = 0

	## Viereck nach oben gerichtet (Godot: Vorderseite = im Uhrzeigersinn von
	## oben gesehen, d. h. Rechte-Hand-Normale zeigt nach -y).
	func add_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
		var base := verts.size()
		verts.append_array(PackedVector3Array([a, b, c, d]))
		for v: Vector3 in [a, b, c, d]:
			uvs.append(Vector2(v.x, v.z))
		if turn(a, b, c) > 0.0:
			indices.append_array(
				PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3])
			)
		else:
			indices.append_array(
				PackedInt32Array([base, base + 2, base + 1, base, base + 3, base + 2])
			)
		tris += 2

	## Dreieck nach oben gerichtet (Windung wird bei Bedarf gedreht).
	func add_tri(a: Vector3, b: Vector3, c: Vector3) -> void:
		if turn(a, b, c) < 0.0:
			var tmp := b
			b = c
			c = tmp
		var base := verts.size()
		verts.append_array(PackedVector3Array([a, b, c]))
		for v: Vector3 in [a, b, c]:
			uvs.append(Vector2(v.x, v.z))
		indices.append_array(PackedInt32Array([base, base + 1, base + 2]))
		tris += 1

	## Drehsinn in der xz-Ebene; > 0 heißt: von oben gesehen im Uhrzeigersinn.
	static func turn(a: Vector3, b: Vector3, c: Vector3) -> float:
		return (b.x - a.x) * (c.z - a.z) - (b.z - a.z) * (c.x - a.x)


## Alle Oberflächen des Netzes plus Dreieckzahlen.
class MeshSet:
	extends RefCounted
	var asphalt := Surface.new()
	var sidewalk := Surface.new()
	var curb := Surface.new()
	var tri_counts := {}


## Baut alle Oberflächen aus dem Car-Graphen; Wendehammer aus [plan].
## Ribbons werden an jedem Knoten um die Abzugsrechtecke zurückgezogen, damit
## Kreuzungsfläche und Bänder aneinandergrenzen ohne Lücke und ohne Überlappung.
static func build(graph: StreetGraph, plan: StreetPlanData) -> MeshSet:
	var meshes := MeshSet.new()
	var junctions := StreetJunction.junction_data(graph)
	for i: int in graph.edges.size():
		var e := graph.edges[i]
		var half := StreetGraph.road_half(e.cls)
		var band := StreetGraph.band_half(e.cls)
		var len := path_length(e.points)
		var s0: float = junctions.get(e.a, {}).get("pull", {}).get(i, 0.0)
		var s1: float = len - junctions.get(e.b, {}).get("pull", {}).get(i, 0.0)
		ribbon(meshes.asphalt, e.points, -half, half, Y_OFFSET, s0, s1)
		if StreetGraph.SIDEWALK_WIDTH[e.cls] > 0.0:
			var w0: float = junctions.get(e.a, {}).get("sw_pull", {}).get(i, 0.0)
			var w1: float = len - junctions.get(e.b, {}).get("sw_pull", {}).get(i, 0.0)
			var y_sw := Y_OFFSET + SIDEWALK_LIFT
			ribbon(meshes.sidewalk, e.points, half, band, y_sw, w0, w1)
			ribbon(meshes.sidewalk, e.points, -band, -half, y_sw, w0, w1)
			ribbon(meshes.curb, e.points, half, half + CURB_WIDTH, Y_OFFSET + CURB_LIFT, w0, w1)
			ribbon(meshes.curb, e.points, -half - CURB_WIDTH, -half, Y_OFFSET + CURB_LIFT, w0, w1)
	for n: int in junctions:
		_fan_junction(meshes, graph, n, junctions[n])
	_culs(meshes, graph, plan)
	meshes.sidewalk = StreetClip.clip_surface(meshes.sidewalk, meshes.asphalt)
	meshes.curb = StreetClip.clip_surface(meshes.curb, meshes.asphalt)
	meshes.tri_counts = {
		"asphalt": meshes.asphalt.tris,
		"sidewalk": meshes.sidewalk.tris,
		"curb": meshes.curb.tris,
	}
	return meshes


## Kreuzungsfläche und Gehweg-Ecken: Triangulierung der Polygone des Knotens,
## dazu der Kantstein entlang der Eck-Kanten zur Fahrbahn.
static func _fan_junction(meshes: MeshSet, graph: StreetGraph, n: int, data: Dictionary) -> void:
	var y := graph.nodes[n].y + Y_OFFSET
	_fan(meshes.asphalt, data["polys"], y)
	_fan(meshes.sidewalk, data.get("sw_polys", []), y + SIDEWALK_LIFT)
	var yc := y + CURB_LIFT
	for curb: Array in data.get("sw_curbs", []):
		var p0: Vector2 = curb[0]
		var p1: Vector2 = curb[1]
		var q0: Vector2 = p0 + curb[2] * CURB_WIDTH
		var q1: Vector2 = p1 + curb[2] * CURB_WIDTH
		meshes.curb.add_quad(
			Vector3(p0.x, yc, p0.y),
			Vector3(p1.x, yc, p1.y),
			Vector3(q1.x, yc, q1.y),
			Vector3(q0.x, yc, q0.y)
		)


static func _fan(surf: Surface, polys: Array, y: float) -> void:
	for poly: PackedVector2Array in polys:
		if poly.size() < 3 or Geometry2D.is_polygon_clockwise(poly):
			continue
		var idx := Geometry2D.triangulate_polygon(poly)
		for t: int in range(0, idx.size(), 3):
			var a := poly[idx[t]]
			var b := poly[idx[t + 1]]
			var c := poly[idx[t + 2]]
			if absf((b - a).cross(c - a)) >= 1e-4:
				surf.add_tri(Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), Vector3(c.x, y, c.y))


## Wendehammer-Scheiben an den Cul-Knoten des Plans.
static func _culs(meshes: MeshSet, graph: StreetGraph, plan: StreetPlanData) -> void:
	for c: StreetPlanData.Point in plan.cul_de_sacs:
		var p := Vector2(c.point.x, c.point.z)
		var best := -1
		var best_d := 3.0
		for n: int in graph.nodes.size():
			var d := Vector2(graph.nodes[n].x, graph.nodes[n].z).distance_to(p)
			if d < best_d:
				best_d = d
				best = n
		if best < 0 or graph.degree_of(best) != 1:
			continue
		var y := graph.nodes[best].y + Y_OFFSET
		var segs := 20
		for i: int in segs:
			var t0 := TAU * float(i) / segs
			var t1 := TAU * float(i + 1) / segs
			var a := p + Vector2(cos(t0), sin(t0)) * CUL_RADIUS
			var b := p + Vector2(cos(t1), sin(t1)) * CUL_RADIUS
			meshes.asphalt.add_tri(Vector3(p.x, y, p.y), Vector3(a.x, y, a.y), Vector3(b.x, y, b.y))


## Band-Streifen von lateral [lo] bis [hi] entlang der Polylinie von Arc [s0]
## bis [s1]. Querschnitte an den Enden und an jedem Zwischenpunkt; dort
## Gehrung (Winkelhalbierende), damit Bögen ohne Keile/Überlappung anschließen.
static func ribbon(
	surf: Surface,
	points: Array[Vector3],
	lo: float,
	hi: float,
	y_off: float,
	s0: float = 0.0,
	s1: float = -1.0
) -> void:
	if s1 < 0.0:
		s1 = path_length(points)
	if s1 - s0 < 1e-3:
		return
	var prev_lo := Vector3.ZERO
	var prev_hi := Vector3.ZERO
	var first := true
	for fr: Array in frames(points, s0, s1):
		var pos: Vector3 = fr[0]
		var off: Vector2 = fr[1]
		var v_lo := Vector3(pos.x + off.x * lo, pos.y + y_off, pos.z + off.y * lo)
		var v_hi := Vector3(pos.x + off.x * hi, pos.y + y_off, pos.z + off.y * hi)
		if not first:
			surf.add_quad(prev_lo, prev_hi, v_hi, v_lo)
		first = false
		prev_lo = v_lo
		prev_hi = v_hi


## Querschnitte [Vector3 Punkt, Vector2 Querversatz je m] von [s0] bis [s1]:
## Enden senkrecht zur Tangente, Zwischenpunkte mit Gehrung (bis 120 Grad).
static func frames(points: Array[Vector3], s0: float, s1: float) -> Array:
	var start := point_at(points, s0)
	var out: Array = [[start[0], _left(start[1])]]
	var acc := 0.0
	for j: int in range(1, points.size() - 1):
		var d0 := _seg_dir(points, j - 1)
		acc += Vector2(points[j].x - points[j - 1].x, points[j].z - points[j - 1].z).length()
		if acc <= s0 + 1e-3 or acc >= s1 - 1e-3:
			continue
		var miter := _left(d0) + _left(_seg_dir(points, j))
		var k := miter.dot(_left(d0))
		miter = miter / k if k > 0.5 else _left(d0)
		out.append([points[j], miter])
	var end := point_at(points, s1)
	out.append([end[0], _left(end[1])])
	return out


static func _left(d: Vector2) -> Vector2:
	return Vector2(-d.y, d.x)


static func _seg_dir(points: Array[Vector3], j: int) -> Vector2:
	var d := Vector2(points[j + 1].x - points[j].x, points[j + 1].z - points[j].z)
	return d.normalized() if d.length_squared() > 1e-12 else Vector2(1, 0)


## Punkt und Tangente bei Arc-Length [s] auf der Polylinie: [Vector3, Vector2].
static func point_at(points: Array[Vector3], s: float) -> Array:
	var acc := 0.0
	for j in points.size() - 1:
		var a := points[j]
		var b := points[j + 1]
		var seg := Vector2(b.x - a.x, b.z - a.z)
		var len := seg.length()
		if acc + len >= s and len > 1e-9:
			var t := (s - acc) / len
			return [a.lerp(b, t), seg / len]
		acc += len
	var last := points[points.size() - 1]
	var prev := points[points.size() - 2] if points.size() > 1 else last
	var d := Vector2(last.x - prev.x, last.z - prev.z)
	return [last, d.normalized() if d.length_squared() > 1e-12 else Vector2(1, 0)]


## Länge der Polylinie in der xz-Ebene.
static func path_length(points: Array[Vector3]) -> float:
	var sum := 0.0
	for j in points.size() - 1:
		sum += Vector2(points[j + 1].x - points[j].x, points[j + 1].z - points[j].z).length()
	return sum
