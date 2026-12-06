class_name MeshFocus
extends RefCounted
## Window filter for the partial rebuild ([StreetMesher.build] with `focus`).


## Only parts whose outline touches [focus] are built (empty [focus] = everything). For the
## partial rebuild of build mode: parts outside can't cover anything in the window.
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
