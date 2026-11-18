class_name StreetMesher
extends RefCounted
## Reine Mesh-Geometrie des Straßennetzes (S2.1): Asphalt-Ribbons entlang der
## Kanten (Klassenbreite), Kreuzungs-Polygone (Vereinigung der Abzugsrechtecke
## der Arme), Wendehammer-Scheiben (r = 11 m), Gehweg- und Kantstein-Bänder
## entlang der Kante, wo die Klasse einen Gehweg hat. Vertex-y aus den
## Kantenpunkten. Keine Nodes.

## Höhenversatz der Bänder über dem Kanten-y.
const Y_OFFSET := 0.05
const SIDEWALK_LIFT := 0.08
const CURB_LIFT := 0.13
## Scheibenradius am Wendehammer in m.
const CUL_RADIUS := 11.0
## Breite des Kantensteins in m.
const CURB_WIDTH := 0.3
## Stützstellen-Abstand der Bänder in m.
const STEP := 2.0


## Eine Dreieckfläche mit Welt-UV (uv = xz).
class Surface:
	extends RefCounted
	var verts: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var indices: PackedInt32Array = PackedInt32Array()
	var tris: int = 0

	func add_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
		var base := verts.size()
		verts.append_array(PackedVector3Array([a, b, c, d]))
		for v: Vector3 in [a, b, c, d]:
			uvs.append(Vector2(v.x, v.z))
		indices.append_array(PackedInt32Array([base, base + 2, base + 1, base, base + 3, base + 2]))
		tris += 2

	## Dreieck nach oben gerichtet (Windung wird bei Bedarf gedreht).
	func add_tri(a: Vector3, b: Vector3, c: Vector3) -> void:
		var cross := (b.x - a.x) * (c.z - a.z) - (b.z - a.z) * (c.x - a.x)
		if cross > 0.0:
			var tmp := b
			b = c
			c = tmp
		var base := verts.size()
		verts.append_array(PackedVector3Array([a, b, c]))
		for v: Vector3 in [a, b, c]:
			uvs.append(Vector2(v.x, v.z))
		indices.append_array(PackedInt32Array([base, base + 1, base + 2]))
		tris += 1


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
			ribbon(meshes.sidewalk, e.points, half, band, Y_OFFSET + SIDEWALK_LIFT, s0, s1)
			ribbon(meshes.sidewalk, e.points, -band, -half, Y_OFFSET + SIDEWALK_LIFT, s0, s1)
			ribbon(meshes.curb, e.points, band - CURB_WIDTH, band, Y_OFFSET + CURB_LIFT, s0, s1)
			ribbon(meshes.curb, e.points, -band, -band + CURB_WIDTH, Y_OFFSET + CURB_LIFT, s0, s1)
	for n: int in junctions:
		_fan_junction(meshes, graph, n, junctions[n])
	_culs(meshes, graph, plan)
	meshes.tri_counts = {
		"asphalt": meshes.asphalt.tris,
		"sidewalk": meshes.sidewalk.tris,
		"curb": meshes.curb.tris,
	}
	return meshes


## Kreuzungsfläche: Triangulierung der Polygone des Knotens.
static func _fan_junction(meshes: MeshSet, graph: StreetGraph, n: int, data: Dictionary) -> void:
	var y := graph.nodes[n].y + Y_OFFSET
	var polys: Array = data["polys"]
	for poly: PackedVector2Array in polys:
		var idx := Geometry2D.triangulate_polygon(poly)
		for t: int in range(0, idx.size(), 3):
			var a := poly[idx[t]]
			var b := poly[idx[t + 1]]
			var c := poly[idx[t + 2]]
			meshes.asphalt.add_tri(Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), Vector3(c.x, y, c.y))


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
## bis [s1].
static func ribbon(
	surf: Surface,
	points: Array[Vector3],
	lo: float,
	hi: float,
	y_off: float,
	s0: float = 0.0,
	s1: float = -1.0
) -> void:
	var length := path_length(points)
	if s1 < 0.0:
		s1 = length
	var steps := 1 if points.size() <= 2 else maxi(1, int(ceil((s1 - s0) / STEP)))
	var step := (s1 - s0) / steps
	var prev_lo := Vector3.ZERO
	var prev_hi := Vector3.ZERO
	for i in steps + 1:
		var s := s0 + float(i) * step
		var pt := point_at(points, s)
		var nrm := Vector2(-pt[1].y, pt[1].x)
		var v_lo := Vector3(pt[0].x + nrm.x * lo, pt[0].y + y_off, pt[0].z + nrm.y * lo)
		var v_hi := Vector3(pt[0].x + nrm.x * hi, pt[0].y + y_off, pt[0].z + nrm.y * hi)
		if i > 0:
			surf.add_quad(prev_lo, prev_hi, v_hi, v_lo)
		prev_lo = v_lo
		prev_hi = v_hi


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
