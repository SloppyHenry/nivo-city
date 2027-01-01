extends "res://tests/test_case.gd"
## The drawn ground below map water is the ground [WaterQuery] reports (figures stand on it):
## river, lake, harbour basin and dam lake of the test map, and the sea in front of a quay.

const Karte := preload("res://tools/dev/abnahme/wasserbau_map.gd")
const MOST := 0.1

var _f: HeightField


func after_each() -> void:
	WaterQuery.reset()


## Mesh points of the fine stage around [param p] (one tile).
func _points(p: Vector2) -> PackedVector3Array:
	var c := _f.cell_of(p.x, p.y)
	var t := Vector2i(c.x / HeightField.TILE, c.y / HeightField.TILE)
	var sub := WaterBed.fine_sub(_f, t, TerrainView.FINE_SUB)
	return TerrainTileMesher.build(_f, t, sub, _f)[0]


## Compares the points of the tile at [param at] that lie in [param area] with the lookup.
func _compare(what: String, at: Vector2, area: Rect2, below: float) -> void:
	var n := 0
	var worst := 0.0
	var deepest := INF
	for v: Vector3 in _points(at):
		if not area.has_point(Vector2(v.x, v.z)):
			continue
		var s := WaterQuery.at(v)
		# Shore cells of a lake reach into the slope: ground over the level is no bed.
		if not s.wet() or v.y + TerrainMesh.SINK >= s.level:
			continue
		n += 1
		worst = maxf(worst, absf(v.y + TerrainMesh.SINK - s.bed))
		deepest = minf(deepest, v.y + TerrainMesh.SINK)
	assert_true(n > 50, "%s: %d Punkte im Wasser" % [what, n])
	assert_true(worst <= MOST, "%s: gezeichnet = abgefragt, Abweichung %.2f m" % [what, worst])
	assert_true(deepest < below, "%s: tiefster Punkt %.2f" % [what, deepest])


func test_drawn_bed_is_the_bed_of_the_lookup() -> void:
	_f = Karte.field(Rect2(-500, -500, 1000, 1200))
	WaterQuery.use_field(_f)
	_compare("Fluss", Vector2(-250, 0), Rect2(-263, -60, 26, 120), -1.5)
	_compare("See", Vector2(260, -140), Rect2(120, -240, 280, 200), -3.0)
	_compare("Becken", Vector2(230, 0), Rect2(200, -20, 60, 40), -2.0)
	_compare("Mauerfront", Vector2(-240, -350), Rect2(-262, -378, 25, 56), -1.9)
	var dam: Dictionary = {}
	for w: Dictionary in _f.waters.works.list:
		if w["art"] == "staumauer":
			dam = w
	var see: Vector2 = dam["see"]
	_compare("Stausee", see, Rect2(see, Vector2.ZERO).grow(60.0), float(dam["pegel"]) - 2.0)


## The sea has a surface of its own ([SeaView]); the ground below it is the real bed, also
## right in front of a quay.
func test_sea_beside_a_quay_shows_its_bed() -> void:
	var f := HeightField.create(Rect2(0, 0, 320, 256))
	for iz: int in f.rows:
		for ix: int in f.cols:
			var x := f.center_of(ix, iz).x
			f.heights[f.idx(ix, iz)] = -2.0 if x < 100.0 else 1.5
			f.water[f.idx(ix, iz)] = 1 if x < 100.0 else 0
	var line := PackedVector2Array([Vector2(100, 40), Vector2(100, 200)])
	f.waters.add_work(WorksBuild.wall(f, "kai", line, 2.0))
	_f = f
	WaterQuery.use_field(f)
	_compare("Meer vor dem Kai", Vector2(60, 120), Rect2(0, 0, 92, 256), -1.9)
	for v: Vector3 in _points(Vector2(60, 120)):
		assert_true(v.x > 92.0 or v.y < SeaView.Y, "Grund über dem Wasser bei %s" % v)


## Flat layers of the surroundings lie higher than the beds: they are open over every bed point
## and closed over dry land.
func test_surroundings_open_over_the_beds() -> void:
	_f = Karte.field(Rect2(-500, -500, 1000, 1200))
	var cut := GroundCut.new()
	var hidden := 0
	var beds := 0
	for t: Vector2i in _f.tiles_in(_f.area()):
		if _f.waters.touches(_f.tile_rect(t)):
			var sub := WaterBed.fine_sub(_f, t, TerrainView.FINE_SUB)
			cut.set_tile(t, TerrainTileMesher.build(_f, t, sub, _f)[4])
	var mask := cut.mask(_f)
	var img := (mask["texture"] as ImageTexture).get_image()
	for at: Vector2 in [Vector2(-250, 0), Vector2(260, -140), Vector2(230, 0)]:
		for v: Vector3 in _points(at):
			var uv: Vector2 = (Vector2(v.x, v.z) + Vector2.ONE - mask["origin"]) / mask["size"]
			if v.y < WorldGround.Y_LAND and uv.x < 1.0 and uv.y < 1.0:
				beds += 1
				var px := Vector2i(uv * Vector2(img.get_size()))
				hidden += 0 if img.get_pixelv(px).r > 0.5 else 1
	assert_true(beds > 500 and hidden == 0, "Grund frei: %d von %d verdeckt" % [hidden, beds])
	var dry: Vector2 = (Vector2(-200, 0) - mask["origin"]) / mask["size"]
	assert_true(img.get_pixelv(Vector2i(dry * Vector2(img.get_size()))).r < 0.5, "Land zu")
	var g := WorldGround.new()
	g.build()
	var before := int(g.tri_counts["GrundLoch"])
	g.cut_for_map(mask)
	assert_true(int(g.tri_counts["GrundLoch"]) > before, "Grundplatte am Wasser geteilt")
	g.cut_for_map({})
	assert_eq(int(g.tri_counts["GrundLoch"]), before, "ohne Kartengewässer wie vorher")
	g.free()


## Who walks or drives on a quay stands on its level land up to the very edge, not on the slope
## the coarse grid makes of it; in front of the wall is deep water at once.
func test_a_quay_carries_up_to_its_edge() -> void:
	var f := HeightField.create(Rect2(0, 0, 320, 256))
	for iz: int in f.rows:
		for ix: int in f.cols:
			var x := f.center_of(ix, iz).x
			f.heights[f.idx(ix, iz)] = -2.0 if x < 100.0 else 1.5
			f.water[f.idx(ix, iz)] = 1 if x < 92.0 else 0
	var line := PackedVector2Array([Vector2(97, 40), Vector2(97, 200)])
	f.waters.add_work(WorksBuild.wall(f, "kai", line, 2.0))
	WaterQuery.use_field(f)
	var deck := float(f.waters.works.list[0]["krone"]) - WorksDeck.TOP_GAP
	var road := RoadHeight.new()
	road.use_surfaces({}, f)
	for x: float in [97.3, 99.0, 105.0]:
		assert_almost_eq(road.ground_at(x, 120.0), deck, 0.02, "Kai bei %.1f" % x)
	for x: float in [96.7, 95.0]:
		var s := WaterQuery.at(Vector3(x, 0.0, 120.0))
		assert_true(s.wet() and s.depth > 1.25, "tief vor der Mauer bei %.1f" % x)
