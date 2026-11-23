class_name MeshFocus
extends RefCounted
## Fenster-Filter für den Teil-Neubau ([StreetMesher.build] mit `focus`).


## Nur Teile, deren Umriss [focus] berührt, werden gebaut (leeres [focus] = alles). Für den
## Teil-Neubau des Bau-Modus: Teile außerhalb können nichts im Fenster überdecken.
static func wanted(focus: Rect2, box: Rect2) -> bool:
	return focus.size == Vector2.ZERO or focus.intersects(box, true)


static func edge_box(e: StreetGraph.Edge) -> Rect2:
	var box := Rect2(Vector2(e.points[0].x, e.points[0].z), Vector2.ZERO)
	for p: Vector3 in e.points:
		box = box.expand(Vector2(p.x, p.z))
	return box.grow(StreetGraph.band_half(e.cls) + 1.0)


static func cluster_box(cl: StreetJunction.Cluster) -> Rect2:
	var box := Rect2()
	var first := true
	for polys: Array in [cl.asphalt, cl.hull, cl.curb]:
		for poly: PackedVector2Array in polys:
			for v: Vector2 in poly:
				box = Rect2(v, Vector2.ZERO) if first else box.expand(v)
				first = false
	return box.grow(1.0)
