extends "res://tests/test_case.gd"
## Regression tests for card 655: detects coplanar overlapping ceiling faces in metro stations,
## tunnels, and train cars, and verifies back-face culling prevents wall/roof caps z-fighting.

const Maps := preload("res://tools/dev/ubahn/metro_map.gd")
const Y_EPS := 0.015
const MIN_CEILING_Y := 2.2


func test_metro_materials_use_backface_culling() -> void:
	assert_eq(
		MetroKit.plain().cull_mode,
		BaseMaterial3D.CULL_BACK,
		"MetroKit.plain must cull back faces so wall tops never z-fight ceilings"
	)
	var code: String = MetroTunnels.SHADER.code
	assert_false(
		code.contains("cull_disabled"), "metro_tunnel.gdshader must not disable backface culling"
	)


func test_detector_catches_coplanar_ceiling_faces() -> void:
	var mesh := _two_ceiling_quads(4.7, 4.7, -1.0, -1.0)
	assert_true(
		_coplanar_ceiling_overlaps(mesh, true) > 0,
		"detector catches coplanar downward ceiling faces"
	)
	var back_to_back := _two_ceiling_quads(4.7, 4.7, -1.0, 1.0)
	assert_true(
		_coplanar_ceiling_overlaps(back_to_back, false) > 0,
		"detector catches opposite-normal overlap when culling is disabled"
	)
	assert_eq(
		_coplanar_ceiling_overlaps(back_to_back, true),
		0,
		"backface culling eliminates opposite-normal ceiling overlap"
	)


func test_metro_tunnel_and_station_walls_have_no_culled_ceiling_zfight() -> void:
	var layout := MetroLayout.of(Maps.make())
	var tunnels := MetroTunnels.create(layout)
	tunnels.update(layout.halls[0].xf.origin)
	assert_eq(tunnels.built(), 1)
	var lids := 0
	for node: Node in tunnels.get_children():
		var mesh := (node as MeshInstance3D).mesh as ArrayMesh
		if mesh != null:
			assert_eq(_coplanar_ceiling_overlaps(mesh, true), 0, "%s has no overlap" % node.name)
		var lid := node.get_node_or_null("Wetterdach") as MeshInstance3D
		if lid != null:
			lids += 1
			assert_eq(lid.layers, 1 << (SnowShelter.PASS_LAYER - 1), "only the shelter sees it")
	assert_eq(lids, 1, "no snow falls into the tunnel")
	tunnels.free()
	MetroLayout.forget()
	for kind: String in ["mittel", "kopf"]:
		var shell := MetroKit.mesh("flach_" + kind, Color.WHITE, "", [MetroKit.RAILS])
		for wall: String in ["beton", "fliesen", "glas"]:
			var wall_mesh := MetroKit.mesh("wand_%s_flach_%s" % [wall, kind], Color.WHITE)
			assert_eq(
				_cross_ceiling_overlaps(shell, wall_mesh, true),
				0,
				"station %s + wall %s has no coplanar ceiling overlap with CULL_BACK" % [kind, wall]
			)
	MetroKit.clear()


func _two_ceiling_quads(y1: float, y2: float, ny1: float, ny2: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_quad(st, y1, ny1)
	_add_quad(st, y2, ny2)
	return st.commit()


func _add_quad(st: SurfaceTool, y: float, ny: float) -> void:
	var a := Vector3(0.0, y, 0.0)
	var b := Vector3(2.0, y, 0.0)
	var c := Vector3(2.0, y, 2.0)
	var d := Vector3(0.0, y, 2.0)
	if ny < 0.0:
		for v: Vector3 in [a, b, c, a, c, d]:
			st.add_vertex(v)
	else:
		for v: Vector3 in [a, c, b, a, d, c]:
			st.add_vertex(v)


func _ceiling_tris(mesh: ArrayMesh, cull_back: bool) -> Array[Array]:
	var out: Array[Array] = []
	for s: int in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var raw_idx: Variant = arrays[Mesh.ARRAY_INDEX]
		var idx: PackedInt32Array = raw_idx if raw_idx is PackedInt32Array else PackedInt32Array()
		var n := idx.size() if not idx.is_empty() else verts.size()
		for k: int in range(0, n, 3):
			var p0 := verts[idx[k]] if not idx.is_empty() else verts[k]
			var p1 := verts[idx[k + 1]] if not idx.is_empty() else verts[k + 1]
			var p2 := verts[idx[k + 2]] if not idx.is_empty() else verts[k + 2]
			var y_min := minf(p0.y, minf(p1.y, p2.y))
			var y_max := maxf(p0.y, maxf(p1.y, p2.y))
			if y_max - y_min > 0.01 or y_min < MIN_CEILING_Y:
				continue
			var norm := (p1 - p0).cross(p2 - p0)
			if norm.length_squared() < 1e-10:
				continue
			var ny := norm.normalized().y
			if cull_back and ny > -0.95:
				continue
			if not cull_back and absf(ny) < 0.95:
				continue
			var r := Rect2(Vector2(p0.x, p0.z), Vector2.ZERO)
			r = r.expand(Vector2(p1.x, p1.z)).expand(Vector2(p2.x, p2.z))
			out.append([y_min, r, (p0 + p1 + p2) / 3.0, p0, p1, p2])
	return out


func _coplanar_ceiling_overlaps(mesh: ArrayMesh, cull_back: bool) -> int:
	var tris := _ceiling_tris(mesh, cull_back)
	var hits := 0
	for i: int in tris.size():
		for j: int in range(i + 1, tris.size()):
			if _pair_overlaps(tris[i], tris[j]):
				hits += 1
	return hits


func _cross_ceiling_overlaps(a: ArrayMesh, b: ArrayMesh, cull_back: bool) -> int:
	var ta := _ceiling_tris(a, cull_back)
	var tb := _ceiling_tris(b, cull_back)
	var hits := 0
	for x: Array in ta:
		for y: Array in tb:
			if _pair_overlaps(x, y):
				hits += 1
	return hits


func _pair_overlaps(a: Array, b: Array) -> bool:
	if absf(float(a[0]) - float(b[0])) > Y_EPS:
		return false
	var ra: Rect2 = a[1]
	var rb: Rect2 = b[1]
	var inter := ra.intersection(rb)
	if inter.size.x <= 0.005 or inter.size.y <= 0.005:
		return false
	var ca: Vector3 = a[2]
	var cb: Vector3 = b[2]
	return (
		Geometry2D.point_is_inside_triangle(
			Vector2(ca.x, ca.z),
			Vector2(b[3].x, b[3].z),
			Vector2(b[4].x, b[4].z),
			Vector2(b[5].x, b[5].z)
		)
		or Geometry2D.point_is_inside_triangle(
			Vector2(cb.x, cb.z),
			Vector2(a[3].x, a[3].z),
			Vector2(a[4].x, a[4].z),
			Vector2(a[5].x, a[5].z)
		)
	)
