class_name StreetJunction
extends RefCounted
## Kreuzungs-Geometrie (S2.1): Abzugslängen der Ribbons und Kreuzungspolygone.


## Pro Knoten: "polys" (Vereinigung der Abzugsrechtecke der Arme) und "pull"
## je Kante — wie weit das Ribbonende in Kantenrichtung vor den Knoten
## zurückgezogen wird. Das Abzugsrechteck eines Arms ist der Bereich zwischen
## Knoten und Ribbonende, Breite = Halbbreite des Arms.
static func junction_data(graph: StreetGraph) -> Dictionary:
	var out := {}
	for n: int in graph.nodes.size():
		var incident: Array[int] = []
		for i: int in graph.edges.size():
			if graph.edges[i].a == n or graph.edges[i].b == n:
				incident.append(i)
		if incident.size() < 2:
			continue
		var c := Vector2(graph.nodes[n].x, graph.nodes[n].z)
		var pull := {}
		var dirs: Array[Vector2] = []
		var halves: Array[float] = []
		var pulls: Array[float] = []
		for i: int in incident:
			var dir := end_tangent(graph.edges[i], n, graph)
			var p := 0.0
			for j: int in incident:
				if j == i:
					continue
				var d := end_tangent(graph.edges[j], n, graph)
				var sin_a := absf(dir.x * d.y - dir.y * d.x)
				if sin_a > 0.3:
					p = maxf(p, StreetGraph.road_half(graph.edges[j].cls) / sin_a)
			pull[i] = p
			dirs.append(dir)
			halves.append(StreetGraph.road_half(graph.edges[i].cls))
			pulls.append(p)
		out[n] = {"polys": _junction_polys(c, dirs, halves, pulls), "pull": pull}
	return out


## Kreuzungsflächen eines Knotens: je Arm das Abzugsrechteck, minus die
## Ribbon-Streifen der übrigen Arme (dort liegt Asphalt der Nachbarkante),
## dann vereinigt.
static func _junction_polys(
	c: Vector2, dirs: Array[Vector2], halves: Array[float], pulls: Array[float]
) -> Array:
	var rects: Array = []
	for i: int in dirs.size():
		var rect := _pullback_rect(c, dirs[i], halves[i], pulls[i])
		if rect.size() < 3:
			continue
		var parts: Array = [rect]
		for j: int in dirs.size():
			if j != i:
				parts = _subtract_all(parts, _strip(c, dirs[j], halves[j], pulls[j]))
		rects.append_array(parts)
	return _union_polys(rects)


## Streifen eines Arms ab Abzugsgrenze (Ribbon-Bereich, weit genug für den Knoten).
static func _strip(c: Vector2, dir: Vector2, half: float, pull: float) -> PackedVector2Array:
	var perp := Vector2(-dir.y, dir.x)
	var far := pull + 200.0
	return PackedVector2Array(
		[
			c + dir * pull - perp * half,
			c + dir * pull + perp * half,
			c + dir * far + perp * half,
			c + dir * far - perp * half,
		]
	)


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
	var perp := Vector2(-dir.y, dir.x)
	return PackedVector2Array(
		[
			c - perp * half,
			c + perp * half,
			c + dir * pull + perp * half,
			c + dir * pull - perp * half,
		]
	)


## Vereinigt überlappende Polygone zu disjunkten Polygonen (Godot-Boolesch).
static func _union_polys(rects: Array) -> Array:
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


## Tangente der Kante [e] am Knoten [n] (Richtung vom Knoten weg).
static func end_tangent(e: StreetGraph.Edge, n: int, graph: StreetGraph) -> Vector2:
	var other: int = e.b if e.a == n else e.a
	var p := Vector2(
		graph.nodes[other].x - graph.nodes[n].x, graph.nodes[other].z - graph.nodes[n].z
	)
	return p.normalized() if p.length_squared() > 1e-12 else Vector2(1, 0)
