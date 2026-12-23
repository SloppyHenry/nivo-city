extends "res://tests/test_case.gd"
## Tests rund um street (zusammengelegt aus 3 Dateien).

# --- street_builder ------------------------------------------------
# Tests for StreetBuilder: meshes per material, few draw calls.


func test_builds_few_mesh_instances() -> void:
	var builder := StreetBuilder.new()
	builder.build()
	var meshes := 0
	for child: Node in builder.get_children():
		if child is MeshInstance3D:
			meshes += 1
			assert_true(
				(child as MeshInstance3D).mesh.get_surface_count() == 1, "eine Fläche je Mesh"
			)
	printerr("S2.4 tri_counts: ", builder.tri_counts, " MeshInstances: ", meshes)
	assert_true(meshes >= 6 and meshes < 150, "Draw Calls < 150: %d" % meshes)
	assert_true(builder.tri_counts["Asphalt"] > 500, "Asphalt vorhanden")
	assert_true(builder.tri_counts["Pflaster"] > 100, "Pflaster vorhanden")
	builder.free()


# --- street_corners ------------------------------------------------
# Tests for the junction model (StreetNodeShape/StreetJunction): sidewalk never lies on asphalt
# (point sampling of the sidewalk triangles), slanted junctions without gaps and
# overlaps, curb at the corners.

const PLAN := "res://resources/city/street_plan.json"
const CELL := 10.0


func _poly(cls: int, a: Vector3, b: Vector3) -> Dictionary:
	return {"cls": cls, "points": [a, b]}


## Real plan: no sidewalk triangle lies (in its interior) on an asphalt triangle.
func test_sidewalk_never_on_asphalt() -> void:
	var plan := StreetPlanData.load_file(PLAN, GroundHeight.new())
	var graph := StreetGraph.build(plan)
	var meshes := StreetMesher.build(graph, plan)
	var bad := _sidewalk_on_asphalt(meshes)
	assert_true(meshes.sidewalk.tris > 500, "Gehweg vorhanden")
	assert_true(bad.is_empty(), "Gehweg auf Asphalt (%d): %s" % [bad.size(), str(bad.slice(0, 5))])


## Sharp-angled junction (Broadway angle 26.6°, MAIN x GRID): asphalt covers
## the hull of half strips + junction area without gaps and singly.
func test_acute_crossing_no_gaps_or_overlaps() -> void:
	var d := Vector3(0.447214, 0.0, 0.894427) * 60.0
	var graph := (
		StreetGraph
		. build_from_polys(
			[
				_poly(StreetGraph.Class.MAIN, -d, d),
				_poly(StreetGraph.Class.GRID, Vector3(0, 0, -60), Vector3(0, 0, 60)),
			]
		)
	)
	var meshes := StreetMesher.build(graph, StreetPlanData.new())
	# The drawn (swept) shape: its curbs run as smooth curves from mouth to mouth.
	var was := StreetSweep.begin(graph, StreetSweep.wanted())
	var jd := StreetJunction.junction_data(graph)
	var n := _center_node(graph)
	assert_eq(graph.degree_of(n), 4, "Kreuzung mit vier Armen")
	var polys: Array = jd[n]["polys"]
	var pulls: Dictionary = jd[n]["pull"]
	StreetSweep.finish(graph, was)
	for gx in range(-30, 31):
		for gy in range(-30, 31):
			var p := Vector2(gx + 0.37, gy + 0.53)
			var expected := _in_any(p, polys)
			for arm: Dictionary in StreetJunction.arms_of(graph, n):
				var dir: Vector2 = arm["dir"]
				var lat := absf(p.x * dir.y - p.y * dir.x)
				if p.dot(dir) >= float(pulls[arm["i"]]) and lat <= float(arm["half"]):
					expected = true
			var cover := _count_strict(meshes.asphalt, p)
			assert_eq(cover >= 1, expected, "Deckung bei %s" % str(p))
			assert_true(cover <= 1, "Überlappung bei %s (cover=%d)" % [str(p), cover])
	assert_true(
		_sidewalk_on_asphalt(meshes).is_empty(),
		"Gehweg nicht auf Asphalt %s" % str(_sidewalk_on_asphalt(meshes).slice(0, 8))
	)
	var curb_area := 0.0
	for poly: PackedVector2Array in StreetJunction.clusters(graph)[jd[n]["cluster"]].curb:
		curb_area += StreetPolygons.area(poly)
	assert_true(curb_area > 1.0, "Kantstein an den Ecken: %.1f m²" % curb_area)


## Oblique crossing (MAIN x GRID at 70°): the roadway of every arm is
## covered right behind the cutback line (turn sweeps used to poke over it and
## a whole ribbon triangle vanished in the clipping).
func test_oblique_crossing_ribbons_complete() -> void:
	var d := Vector3(cos(deg_to_rad(70.0)), 0.0, sin(deg_to_rad(70.0))) * 70.0
	var graph := (
		StreetGraph
		. build_from_polys(
			[
				_poly(StreetGraph.Class.MAIN, Vector3(-70, 0, 0), Vector3(70, 0, 0)),
				_poly(StreetGraph.Class.GRID, -d, d),
			]
		)
	)
	var meshes := StreetMesher.build(graph, StreetPlanData.new())
	var dir := Vector2(d.x, d.z).normalized()
	var side := Vector2(-dir.y, dir.x)
	for s: float in [18.0, 20.0, 22.0, 26.0]:
		for lat: float in [-3.1, -1.7, 1.7, 3.1]:
			for sign: float in [1.0, -1.0]:
				var p := (dir * s + side * lat) * sign
				assert_true(_count_strict(meshes.asphalt, p) >= 1, "Asphalt bei %s" % str(p))


func _center_node(graph: StreetGraph) -> int:
	for n: int in graph.nodes.size():
		if Vector2(graph.nodes[n].x, graph.nodes[n].z).length() < 0.5:
			return n
	return -1


## Samples per sidewalk triangle (centroid and corners pulled toward the
## centroid) that lie strictly inside an asphalt triangle.
func _sidewalk_on_asphalt(meshes: StreetMesher.MeshSet) -> Array:
	var cells := _cells(meshes.asphalt)
	var sw := meshes.sidewalk
	var bad: Array = []
	for t in range(0, sw.indices.size(), 3):
		var a := _xz(sw.verts[sw.indices[t]])
		var b := _xz(sw.verts[sw.indices[t + 1]])
		var c := _xz(sw.verts[sw.indices[t + 2]])
		var g := (a + b + c) / 3.0
		if absf((b - a).cross(c - a)) < 0.02:
			continue
		for p: Vector2 in [g, g.lerp(a, 0.8), g.lerp(b, 0.8), g.lerp(c, 0.8)]:
			if _count_strict(meshes.asphalt, p, cells, sw.verts[sw.indices[t]].y) > 0:
				bad.append(p)
				break
	return bad


## [y] set: only asphalt on the same level counts (bridge over street is allowed).
func _count_strict(
	surf: StreetMesher.Surface, p: Vector2, cells: Dictionary = {}, y: float = NAN
) -> int:
	var cand: Array = []
	if cells.is_empty():
		cand = range(0, surf.indices.size(), 3)
	else:
		cand = cells.get(Vector2i(floori(p.x / CELL), floori(p.y / CELL)), [])
	var n := 0
	for t: int in cand:
		if not is_nan(y) and absf(surf.verts[surf.indices[t]].y - y) > GraphGeometry.LEVEL_GAP:
			continue
		var a := _xz(surf.verts[surf.indices[t]])
		var b := _xz(surf.verts[surf.indices[t + 1]])
		var c := _xz(surf.verts[surf.indices[t + 2]])
		var d1 := (b - a).cross(p - a)
		var d2 := (c - b).cross(p - b)
		var d3 := (a - c).cross(p - c)
		var eps := 1e-4
		if (d1 > eps and d2 > eps and d3 > eps) or (d1 < -eps and d2 < -eps and d3 < -eps):
			n += 1
	return n


## Spatial hash: cell -> triangle start indices (triangle in all touched cells).
func _cells(surf: StreetMesher.Surface) -> Dictionary:
	var cells := {}
	for t in range(0, surf.indices.size(), 3):
		var a := _xz(surf.verts[surf.indices[t]])
		var b := _xz(surf.verts[surf.indices[t + 1]])
		var c := _xz(surf.verts[surf.indices[t + 2]])
		var lo := a.min(b).min(c)
		var hi := a.max(b).max(c)
		for cx in range(floori(lo.x / CELL), floori(hi.x / CELL) + 1):
			for cy in range(floori(lo.y / CELL), floori(hi.y / CELL) + 1):
				var key := Vector2i(cx, cy)
				if not cells.has(key):
					cells[key] = []
				cells[key].append(t)
	return cells


static func _xz(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


static func _in_any(p: Vector2, polys: Array) -> bool:
	for poly: PackedVector2Array in polys:
		if Geometry2D.is_point_in_polygon(p, poly):
			return true
	return false


# --- street_furniture ----------------------------------------------
# Street furniture snaps to the sidewalk, the roadway stays free.


func _bands() -> Array[BuildingSnap.Band]:
	var b := BuildingSnap.Band.new(Vector2(-50, 0), Vector2(50, 0), 7.0)
	b.road = 4.0
	return [b]


func test_curb_and_back_row() -> void:
	var lamp := StreetFurnitureSnap.place("props/parklaterne_neon", Vector2(3, 9), _bands())
	assert_true(lamp["ok"])
	assert_true(Vector2(lamp["pos"]).distance_to(Vector2(3, 4.6)) < 0.01)
	assert_true(absf(float(lamp["rot"])) < 0.01, "Front zur Fahrbahn")
	var bench := StreetFurnitureSnap.place(
		"props/parkbank_klassisch_neon", Vector2(3, -2), _bands()
	)
	assert_true(Vector2(bench["pos"]).distance_to(Vector2(3, -6.4)) < 0.01)


func test_road_blocked_and_free_far_away() -> void:
	var bands := _bands()
	var free := StreetFurnitureSnap.place("strasse/poller", Vector2(0, 1), bands, true)
	assert_false(free["ok"])
	var far := StreetFurnitureSnap.place("strasse/poller", Vector2(0, 40), bands)
	assert_true(far["ok"])
	assert_eq(far["pos"], Vector2(0, 40))
	assert_true(is_nan(float(far["rot"])))


func test_without_sidewalk_stands_beside() -> void:
	var b := BuildingSnap.Band.new(Vector2.ZERO, Vector2(10, 0), 12.0)
	b.road = 12.0
	assert_true(StreetFurnitureSnap.offset("strasse/poller", b) > 12.0)


func test_catalog_keys_fit_map_format() -> void:
	var m := MapData.new()
	m.map_name = "Test"
	for key: String in GreeneryCatalog.all_keys():
		m.greenery_objects.append({"key": key, "x": 0.0, "z": 0.0, "rot": 0.0, "scale": 1.0})
		assert_true(ResourceLoader.exists(BuildingAssets.path(key)), key)
	assert_true(MapValidator.validate(MapCodec.to_dict(m)).is_empty())
