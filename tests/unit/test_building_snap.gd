extends "res://tests/test_case.gd"
## Tests for the building editor's grid (BuildingSnap) and the catalog.

const RECT := Rect2(-5, -4, 10, 8)


func _road() -> Array[BuildingSnap.Band]:
	var out: Array[BuildingSnap.Band] = [
		BuildingSnap.Band.new(Vector2(0, 0), Vector2(100, 0), 10.0)
	]
	return out


func _square(c: Vector2, s: float) -> PackedVector2Array:
	var h := s * 0.5
	return PackedVector2Array(
		[c + Vector2(-h, -h), c + Vector2(h, -h), c + Vector2(h, h), c + Vector2(-h, h)]
	)


func _box(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array(
		[r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	)


## Only points inside the polygon are built on (slanted selection).
func test_fill_only_inside_polygon() -> void:
	var keys: Array[String] = ["a/x"]
	var tri := PackedVector2Array([Vector2(0, 0), Vector2(100, 40), Vector2(0, 40)])
	var taken: Array[PackedVector2Array] = []
	var out := BuildingSnap.fill(tri, keys, {"a/x": RECT}, _road(), taken)
	assert_true(out.size() > 0)
	for e: Dictionary in out:
		assert_true(Geometry2D.is_point_in_polygon(Vector2(e["x"], e["z"]), tri))


func _front(rot: float) -> Vector3:
	return Basis(Vector3.UP, deg_to_rad(rot)) * Vector3(0, 0, -1)


func test_grid() -> void:
	assert_eq(BuildingSnap.snap_to_grid(Vector2(1.4, -2.6)), Vector2(1, -3))


## South side: the front faces −Z toward the street, the front edge at the band edge.
func test_snap_south_side() -> void:
	var s := BuildingSnap.snap(Vector2(33.3, 25), RECT, _road())
	assert_true(s["snapped"])
	var pos: Vector2 = s["pos"]
	assert_almost_eq(pos.x, 33.0, 0.01)
	assert_almost_eq(pos.y, 14.1, 0.01)
	assert_almost_eq(_front(s["rot"]).z, -1.0, 0.01)


func test_snap_north_side() -> void:
	var s := BuildingSnap.snap(Vector2(50, -30), RECT, _road())
	var pos: Vector2 = s["pos"]
	assert_almost_eq(pos.y, -14.1, 0.01)
	assert_almost_eq(_front(s["rot"]).z, 1.0, 0.01)


func test_far_away_is_free_grid() -> void:
	assert_false(BuildingSnap.snap(Vector2(50, 500), RECT, _road())["snapped"])


func test_rotate_step() -> void:
	assert_almost_eq(BuildingSnap.rotate_step(270.0), 0.0, 0.001)


func test_collides() -> void:
	assert_true(BuildingSnap.collides(_square(Vector2(50, 0), 4), _road()))
	assert_true(BuildingSnap.collides(_square(Vector2(50, 11), 4), _road()))
	assert_false(BuildingSnap.collides(_square(Vector2(50, 30), 4), _road()))


func test_snapped_building_does_not_collide() -> void:
	var s := BuildingSnap.snap(Vector2(33.3, 25), RECT, _road())
	var poly := BuildingSnap.footprint(s["pos"], s["rot"], RECT)
	assert_false(BuildingSnap.collides(poly, _road()))


## Filling: both sides of the street, nothing overlaps, nothing on the street.
func test_fill() -> void:
	var keys: Array[String] = ["a/x", "a/y"]
	var rects := {"a/x": RECT, "a/y": Rect2(-3, -6, 6, 12)}
	var taken: Array[PackedVector2Array] = []
	var out := BuildingSnap.fill(_box(Rect2(0, -40, 100, 80)), keys, rects, _road(), taken)
	assert_true(out.size() >= 12)
	var polys: Array[PackedVector2Array] = []
	for e: Dictionary in out:
		var poly := BuildingSnap.footprint(Vector2(e["x"], e["z"]), e["rot"], rects[e["key"]])
		assert_false(BuildingSnap.collides(poly, _road()))
		assert_false(GlbPlacement.overlaps(poly, polys))
		polys.append(poly)
	assert_true(out[0]["key"] != out[1]["key"])


func test_fill_respects_taken() -> void:
	var keys: Array[String] = ["a/x"]
	var taken: Array[PackedVector2Array] = [_square(Vector2(50, 20), 200)]
	var out := BuildingSnap.fill(_box(Rect2(0, 0, 100, 40)), keys, {"a/x": RECT}, _road(), taken)
	assert_eq(out.size(), 0)


func test_catalog_tabs_from() -> void:
	var lists: Array[Dictionary] = [{"A": ["g/x", "g/y", "g/fehlt"]}, {"A": ["g/x"], "B": ["h/z"]}]
	var keys: Array[String] = ["g/x", "g/y", "h/z", "k/w", "baeume/eiche"]
	var tabs := BuildingCatalog.tabs_from(lists, keys)
	assert_eq(tabs["A"], ["g/x", "g/y"] as Array[String])
	assert_eq(tabs["B"], ["h/z"] as Array[String])
	assert_eq(tabs[BuildingCatalog.OTHER], ["k/w"] as Array[String])
	assert_eq(tabs.size(), 3)


func test_catalog_real() -> void:
	assert_true(BuildingCatalog.scan_keys().has("hochhaeuser/artdeco"))
	assert_true(BuildingCatalog.tabs().has("TÜRMEVIERTEL"))
	assert_eq(BuildingCatalog.label_of("hochhaeuser/buero_glas"), "Büro Glas")


## Taken spot: the building slides along the street to the next free one.
func test_snap_free_slides() -> void:
	var taken: Array[PackedVector2Array] = [_square(Vector2(50, 14), 10)]
	var s := BuildingSnap.snap_free(Vector2(50, 25), RECT, _road(), taken)
	assert_true(s["free"])
	var pos: Vector2 = s["pos"]
	assert_true(absf(pos.x - 50.0) >= 10.0 and absf(pos.x - 50.0) < 13.0)
	assert_almost_eq(pos.y, 14.1, 0.01)


func test_corner_aligns_to_cross_street() -> void:
	var bands: Array[BuildingSnap.Band] = [
		BuildingSnap.Band.new(Vector2(0, 0), Vector2(100, 0), 10.0),
		BuildingSnap.Band.new(Vector2(60, -50), Vector2(60, 50), 8.0),
	]
	var s := BuildingSnap.snap_free(Vector2(48, 20), RECT, bands, [], 0.0)
	assert_true(bool(s["free"]))
	assert_true(bool(s.get("corner", false)))
	var pos: Vector2 = s["pos"]
	assert_almost_eq(pos.y, 15.1, 0.01)
	var poly := BuildingSnap.footprint(pos, float(s["rot"]), RECT)
	var maxx := poly[0].x
	var minx := poly[0].x
	for v: Vector2 in poly:
		if v.x > maxx:
			maxx = v.x
		if v.x < minx:
			minx = v.x
	assert_almost_eq(maxx, 51.9, 0.05)
	assert_false(BuildingSnap.collides(poly, bands))
	var mind := absf(poly[0].x - 60.0)
	for v: Vector2 in poly:
		var dd := absf(v.x - 60.0)
		if dd < mind:
			mind = dd
	assert_almost_eq(mind, 8.1, 0.05)


func test_no_corner_far_from_cross_street() -> void:
	var bands: Array[BuildingSnap.Band] = [
		BuildingSnap.Band.new(Vector2(0, 0), Vector2(100, 0), 10.0),
		BuildingSnap.Band.new(Vector2(60, -50), Vector2(60, 50), 8.0),
	]
	var s := BuildingSnap.snap_free(Vector2(20, 20), RECT, bands, [], 0.0)
	assert_false(bool(s.get("corner", false)))
	var pos: Vector2 = s["pos"]
	assert_almost_eq(pos.x, 20.0, 0.01)


## Magnet: in the middle of the block (far from the cross street) the building stays where it is.
func test_corner_magnet_only_near() -> void:
	var bands: Array[BuildingSnap.Band] = [
		BuildingSnap.Band.new(Vector2(0, 0), Vector2(100, 0), 10.0),
		BuildingSnap.Band.new(Vector2(60, -50), Vector2(60, 50), 8.0),
	]
	var taken: Array[PackedVector2Array] = []
	var s := BuildingSnap.snap_free(Vector2(36, 20), RECT, bands, taken)
	assert_false(s.get("corner", false))
	assert_almost_eq(Vector2(s["pos"]).x, 36.0, 0.01)
