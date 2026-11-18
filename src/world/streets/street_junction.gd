class_name StreetJunction
extends RefCounted
## Kreuzungs-Geometrie (S2.1): Abzugslängen der Ribbons und Kreuzungspolygone.

## Länge der Hilfsstreifen für Schnitt-Tests in m.
const STRIP_LEN := 200.0
## Höchstens dieser Anteil der Kantenlänge wird je Ende abgezogen.
const MAX_PULL_SHARE := 0.45
## Fase an Ecken nur, wenn die Ecke höchstens so viele Halbbreiten vom
## Ribbon-Ende entfernt liegt.
const CHAMFER_SHARE := 1.5


## Pro Knoten: "polys" (Vereinigung der Abzugsrechtecke der Arme) und "pull"
## je Kante — wie weit das Ribbonende in Kantenrichtung vor den Knoten
## zurückgezogen wird. Das Abzugsrechteck eines Arms ist der Bereich zwischen
## Knoten und Ribbonende, Breite = Halbbreite des Arms. Der Abzug reicht bis
## hinter die Überlappung mit jedem Nachbararm (auch bei spitzen Winkeln), ist
## aber auf [MAX_PULL_SHARE] der Kantenlänge begrenzt ("capped": Kante -> true,
## wenn die Begrenzung griff; dann überlappt das Ribbon den Nachbararm).
static func junction_data(graph: StreetGraph) -> Dictionary:
	var out := {}
	for n: int in graph.nodes.size():
		var arms := arms_of(graph, n)
		if arms.size() < 2:
			continue
		var c := Vector2(graph.nodes[n].x, graph.nodes[n].z)
		var pull := {}
		var capped := {}
		var dirs: Array[Vector2] = []
		var halves: Array[float] = []
		var pulls: Array[float] = []
		for arm: Dictionary in arms:
			var p := 0.0
			for other: Dictionary in arms:
				if other["i"] != arm["i"]:
					p = maxf(p, overlap_pull(arm["dir"], arm["half"], other["dir"], other["half"]))
			var cap := float(arm["len"]) * MAX_PULL_SHARE
			capped[arm["i"]] = p > cap
			p = minf(p, cap)
			pull[arm["i"]] = p
			dirs.append(arm["dir"])
			halves.append(arm["half"])
			pulls.append(p)
		var polys := _junction_polys(c, dirs, halves, pulls)
		out[n] = {"polys": polys, "pull": pull, "capped": capped}
	StreetCorners.add_to(graph, out)
	return out


## Arme des Knotens [n]: je inzidenter Kante {"i", "dir", "half", "band", "len"}.
static func arms_of(graph: StreetGraph, n: int) -> Array:
	var arms: Array = []
	for i: int in graph.edges.size():
		var e := graph.edges[i]
		if e.a == n or e.b == n:
			var arm := {"i": i, "dir": end_tangent(e, n, graph)}
			arm["half"] = StreetGraph.road_half(e.cls)
			arm["band"] = StreetGraph.band_half(e.cls)
			arm["len"] = StreetMesher.path_length(e.points)
			arms.append(arm)
	return arms


## Abstand ab Knoten entlang [d_i], ab dem der Halbstreifen (Breite ±[w_i])
## frei vom Halbstreifen des anderen Arms (±[w_j]) ist. Exakt für jeden Winkel:
## größte Projektion der Schnittfläche beider Streifen auf [d_i].
static func overlap_pull(d_i: Vector2, w_i: float, d_j: Vector2, w_j: float) -> float:
	var a := rect(Vector2.ZERO, d_i, 0.0, STRIP_LEN, w_i)
	var b := rect(Vector2.ZERO, d_j, 0.0, STRIP_LEN, w_j)
	var best := 0.0
	for poly: PackedVector2Array in Geometry2D.intersect_polygons(a, b):
		for v: Vector2 in poly:
			best = maxf(best, v.dot(d_i))
	return best


## Rechteck entlang [dir] ab [c] von [s0] bis [s1], lateral ±[half].
static func rect(c: Vector2, dir: Vector2, s0: float, s1: float, half: float) -> PackedVector2Array:
	var perp := Vector2(-dir.y, dir.x) * half
	return PackedVector2Array(
		[c + dir * s0 - perp, c + dir * s0 + perp, c + dir * s1 + perp, c + dir * s1 - perp]
	)


## Kreuzungsflächen eines Knotens: je Arm das Abzugsrechteck plus Keile
## zwischen benachbarten Armen ([method _wedges]), jeweils minus die
## Ribbon-Streifen aller Arme, vereinigt.
static func _junction_polys(
	c: Vector2, dirs: Array[Vector2], halves: Array[float], pulls: Array[float]
) -> Array:
	var pieces: Array = _wedges(c, dirs, halves, pulls)
	for i: int in dirs.size():
		var rect_i := _pullback_rect(c, dirs[i], halves[i], pulls[i])
		if rect_i.size() >= 3:
			pieces.append(rect_i)
	var out: Array = []
	for piece: PackedVector2Array in pieces:
		var parts: Array = [piece]
		for j: int in dirs.size():
			parts = _subtract_all(parts, _strip(c, dirs[j], halves[j], pulls[j]))
		out.append_array(parts)
	return union_polys(out)


## Füllstücke zwischen winkelbenachbarten Armen i -> j (gegen den Uhrzeigersinn):
## Bei Zwischenwinkel > 180° (Außenseite eines Knicks) das Polygon Mitte –
## Fahrbahnränder – Ribbon-Ecken; bei < 180° eine Fase zwischen den beiden
## Ribbon-Ecken, sofern die Ecke der Fahrbahnränder nah genug liegt (sonst
## bleibt die scharfe Ecke).
static func _wedges(
	c: Vector2, dirs: Array[Vector2], halves: Array[float], pulls: Array[float]
) -> Array:
	var order: Array = range(dirs.size())
	order.sort_custom(func(x: int, y: int) -> bool: return dirs[x].angle() < dirs[y].angle())
	var out: Array = []
	for k: int in order.size():
		var i: int = order[k]
		var j: int = order[(k + 1) % order.size()]
		var alpha := fposmod(dirs[j].angle() - dirs[i].angle(), TAU)
		if order.size() == 1 or absf(alpha - PI) < 0.01:
			continue
		var side_i := Vector2(-dirs[i].y, dirs[i].x) * halves[i]
		var side_j := Vector2(dirs[j].y, -dirs[j].x) * halves[j]
		var e_i := c + side_i + dirs[i] * pulls[i]
		var e_j := c + side_j + dirs[j] * pulls[j]
		if alpha > PI:
			out.append(PackedVector2Array([c, c + side_j, e_j, e_i, c + side_i]))
			continue
		var y: Variant = Geometry2D.line_intersects_line(c + side_i, dirs[i], c + side_j, dirs[j])
		if y == null:
			continue
		var reach := CHAMFER_SHARE * maxf(halves[i], halves[j])
		if e_i.distance_to(y) <= reach and e_j.distance_to(y) <= reach:
			out.append(PackedVector2Array([e_i, y, e_j]))
	return out


## Streifen eines Arms ab Abzugsgrenze (Ribbon-Bereich, weit genug für den Knoten).
static func _strip(c: Vector2, dir: Vector2, half: float, pull: float) -> PackedVector2Array:
	return rect(c, dir, pull, pull + STRIP_LEN, half)


## Zieht [cutter] von jedem Polygon in [parts] ab.
static func _subtract_all(parts: Array, cutter: PackedVector2Array) -> Array:
	var out: Array = []
	for part: Variant in parts:
		var diff: Array[PackedVector2Array] = Geometry2D.clip_polygons(part, cutter)
		out.append_array(diff)
	return out


## Abzugsrechteck eines Arms: von der Knotenmitte bis [pull] in Kantenrichtung,
## lateral ±[half]. Leer, wenn [pull] praktisch 0 ist.
static func _pullback_rect(
	c: Vector2, dir: Vector2, half: float, pull: float
) -> PackedVector2Array:
	if pull < 1e-6:
		return PackedVector2Array()
	return rect(c, dir, 0.0, pull, half)


## Vereinigt überlappende Polygone zu disjunkten Polygonen (Godot-Boolesch).
static func union_polys(rects: Array) -> Array:
	var polys: Array = []
	for r: Variant in rects:
		var poly: PackedVector2Array = r
		if poly.size() < 3:
			continue
		var cur := poly
		var changed := true
		while changed:
			changed = false
			for k: int in polys.size():
				var merged: Array[PackedVector2Array] = Geometry2D.merge_polygons(cur, polys[k])
				if merged.size() == 1:
					cur = merged[0]
					polys.remove_at(k)
					changed = true
					break
		polys.append(cur)
	return polys


## Tangente der Kante [e] am Knoten [n] (Richtung vom Knoten weg): Richtung
## des ersten bzw. letzten Polylinien-Segments, nicht die Sehne zum Nachbarn.
static func end_tangent(e: StreetGraph.Edge, n: int, graph: StreetGraph) -> Vector2:
	var pts := e.points
	var p := Vector2.ZERO
	if pts.size() >= 2:
		var k := pts.size()
		p = Vector2(pts[1].x - pts[0].x, pts[1].z - pts[0].z)
		if e.a != n:
			p = Vector2(pts[k - 2].x - pts[k - 1].x, pts[k - 2].z - pts[k - 1].z)
	else:
		var other: int = e.b if e.a == n else e.a
		p = Vector2(
			graph.nodes[other].x - graph.nodes[n].x, graph.nodes[other].z - graph.nodes[n].z
		)
	return p.normalized() if p.length_squared() > 1e-12 else Vector2(1, 0)
