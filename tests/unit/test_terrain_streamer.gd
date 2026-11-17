extends "res://tests/test_case.gd"
## Tests für TerrainStreamer: Band-Grenzen aus der Tabelle, Schritt je Abstand,
## Kachel-Ursprünge, geteilte Kante, Freigabe und die grobe Mesh der Horizon.

const MAP_PATH := "res://resources/world/world_map.json"
const CAM := Vector2(0.0, 0.0)
const TILE := TerrainMesher.TILE

## Die gemessenen Kachel-Zahlen um die Kamera (0, 0): 60, 148, 368.
const TILE_COUNTS: Array[int] = [60, 148, 368]
## Die gemessene Eckpunkt-Zahl der groben Mesh über ±5000 bei Schritt 80
## (nach dem push_out-Fix: nur noch voll innen liegende Rasterzellen zerfallen).
const COARSE_VERTS := 93150

var _field: HeightField = null
var _uses: LandUseMap = null


## Höhenfeld und Landnutzung; werden einmal geladen und dann nur gelesen.
func before_each() -> void:
	if _field == null:
		_field = HeightField.load_file()
		_uses = LandUseMap.from_map(WorldMapData.load_file(MAP_PATH))
	assert_true(_field != null and _uses != null, "Kartendaten fehlen.")


func _tile(origin: Vector2, step: int) -> TerrainMesher.Tile:
	return TerrainMesher.build_tile(_field, _uses, origin, step)


## Die grobe Mesh über die ganze Karte mit dem Drop [drop] als Höhe.
func _area(drop: float) -> TerrainMesher.Tile:
	var span := float(_field.size - 1) * _field.cell
	var to := _field.origin + Vector2(span, span)
	return TerrainMesher.build_area(
		_field, _uses, _field.origin, to, TerrainStreamer.COARSE_STEP, drop
	)


## Die Höhe des Eckpunktes an (x, z); sonst -9999, dann fehlt der Punkt im Raster.
func _y_of(tile: TerrainMesher.Tile, x: float, z: float) -> float:
	for i: int in range(tile.verts.size()):
		if absf(tile.verts[i].x - x) < 0.01 and absf(tile.verts[i].z - z) < 0.01:
			return tile.verts[i].y
	return -9999.0


## Die Band-Grenzen sind gemessen; sie sind die Mittelwerte der Sichtweiten-Tabelle.
func test_band_limits_from_view_ranges() -> void:
	var limits: Array[Array] = [
		[220.0, 360.0, 750.0, 1000.0],
		[320.0, 560.0, 1200.0, 1600.0],
		[420.0, 810.0, 1900.0, 2600.0],
	]
	for stage: int in range(3):
		for band: int in range(4):
			var wanted := float(limits[stage][band])
			assert_eq(
				TerrainStreamer.band_limit(stage, band),
				wanted,
				"Bandgrenze Stufe %d Band %d." % [stage, band]
			)
		var mid := (ViewRanges.end(stage, 1) + ViewRanges.end(stage, 2)) * 0.5
		assert_eq(TerrainStreamer.band_limit(stage, 2), mid, "Band 2 ist kein Mittelwert.")
		assert_eq(ViewRanges.camera_far(stage), limits[stage][3], "Das letzte Band ist camera_far.")


## Der Schritt je Abstand: 4, 8, 16, 32 und -1 jenseits der Sichtweite.
func test_step_for_distance() -> void:
	assert_eq(TerrainStreamer.step_for(220.0, 0), 4, "220 m ist nicht Schritt 4.")
	assert_eq(TerrainStreamer.step_for(221.0, 0), 8, "221 m ist nicht Schritt 8.")
	assert_eq(TerrainStreamer.step_for(360.0, 0), 8, "360 m ist nicht Schritt 8.")
	assert_eq(TerrainStreamer.step_for(361.0, 0), 16, "361 m ist nicht Schritt 16.")
	assert_eq(TerrainStreamer.step_for(750.0, 0), 16, "750 m ist nicht Schritt 16.")
	assert_eq(TerrainStreamer.step_for(751.0, 0), 32, "751 m ist nicht Schritt 32.")
	assert_eq(TerrainStreamer.step_for(1000.0, 0), 32, "1000 m ist nicht Schritt 32.")
	assert_eq(TerrainStreamer.step_for(1001.0, 0), -1, "1001 m ist jenseits der Sichtweite.")
	assert_eq(TerrainStreamer.step_for(2600.0, 2), 32, "2600 m auf Stufe 2 ist nicht Schritt 32.")
	assert_eq(TerrainStreamer.step_for(2601.0, 2), -1, "2601 m auf Stufe 2 ist zu fern.")


## Eine zu grobe Kachel wird beim Näherkommen nachgebaut, eine feine nie vergröbert.
func test_needs_refine_when_closer() -> void:
	assert_true(TerrainStreamer.needs_refine(32, 100.0, 0), "32er-Kachel bei 100 m bleibt grob.")
	assert_true(TerrainStreamer.needs_refine(16, 300.0, 0), "16er-Kachel bei 300 m bleibt grob.")
	assert_false(TerrainStreamer.needs_refine(8, 300.0, 0), "8er-Kachel bei 300 m passt.")
	assert_false(TerrainStreamer.needs_refine(4, 900.0, 0), "feine Kachel wird nicht vergröbert.")
	assert_false(TerrainStreamer.needs_refine(32, 5000.0, 0), "jenseits der Sicht kein Nachbau.")


## Die Ursprünge sind Vielfache von 256, reichen bis camera_far und sind geordnet.
func test_origins_reach_the_view() -> void:
	for stage: int in range(3):
		var origins := TerrainStreamer.origins_for(CAM, stage)
		var far := ViewRanges.camera_far(stage)
		assert_eq(origins.size(), TILE_COUNTS[stage], "Kachel-Zahl auf Stufe %d." % stage)
		assert_true(origins.size() > 0, "Keine Kachel auf Stufe %d." % stage)
		var uneven := 0
		var beyond := 0
		var unsorted := 0
		var prior := 0.0
		for index: int in range(origins.size()):
			var origin: Vector2 = origins[index]
			if fmod(origin.x, TILE) != 0.0 or fmod(origin.y, TILE) != 0.0:
				uneven += 1
			var dist := TerrainStreamer.rect_distance(origin, CAM)
			if dist > far + 0.0001 or not TerrainStreamer.reaches(origin, CAM, far):
				beyond += 1
			if index > 0 and dist < prior - 0.0001:
				unsorted += 1
			prior = dist
		assert_eq(uneven, 0, "Ursprünge außerhalb des 256-Rasters: %d." % uneven)
		assert_eq(beyond, 0, "Kacheln über camera_far: %d." % beyond)
		assert_eq(unsorted, 0, "Kacheln nicht nach Abstand geordnet: %d." % unsorted)
		assert_eq(
			TerrainStreamer.rect_distance(origins[0], CAM),
			0.0,
			"erste Kachel ist nicht die näheste"
		)


## Zwei benachbarte Ursprünge haben dieselben Höhen auf der gemeinsamen Kante,
## auch wenn beide einen verschiednen Schritt bauen.
func test_neighbour_tiles_share_edge() -> void:
	var near := Vector2(0.0, 256.0)
	var far := Vector2(256.0, 256.0)
	var step_near := TerrainStreamer.step_for(TerrainStreamer.rect_distance(near, CAM), 0)
	var step_far := TerrainStreamer.step_for(TerrainStreamer.rect_distance(far, CAM), 0)
	assert_true(step_near < step_far, "die Nachbarkachel hat nicht den groberen Schritt")
	var small := _tile(near, step_near)
	var large := _tile(far, step_far)
	var fine := TerrainMesher.heights_along(small, 0, 256.0)
	var coarse := TerrainMesher.heights_along(large, 0, 256.0)
	assert_true(fine.size() > 0, "keine Höhe auf der Kante x = 256")
	var missing := 0
	var uneven := 0
	for key: int in coarse.keys():
		if not fine.has(key):
			missing += 1
			continue
		if absf(float(fine[key]) - float(coarse[key])) > 0.0001:
			uneven += 1
	assert_eq(missing, 0, "Kantenpunkte der großen Kachel fehlen: %d." % missing)
	assert_eq(uneven, 0, "ungleiche Höhen auf der gemeinsamen Kante: %d." % uneven)


## Freigegeben wird über 1,3 × Bandende; knapp darunter bleibt die Kachel liegen.
func test_free_beyond_build_distance() -> void:
	assert_true(
		TerrainStreamer.freed(Vector2(0.0, 512.0), CAM, 4, 0), "4-m-Kachel bleibt bei 512 m."
	)
	assert_false(
		TerrainStreamer.freed(Vector2(0.0, 256.0), CAM, 4, 0), "4-m-Kachel geht bei 256 m."
	)
	assert_true(
		TerrainStreamer.freed(Vector2(0.0, 512.0), CAM, 8, 0), "8-m-Kachel bleibt bei 512 m."
	)
	assert_false(
		TerrainStreamer.freed(Vector2(0.0, 256.0), CAM, 8, 0), "8-m-Kachel geht bei 256 m."
	)
	assert_true(
		TerrainStreamer.freed(Vector2(0.0, 1536.0), CAM, 32, 0), "32-m-Kachel bleibt bei 1536 m."
	)
	assert_false(
		TerrainStreamer.freed(Vector2(0.0, 1280.0), CAM, 32, 0), "32-m-Kachel geht bei 1280 m."
	)
	assert_true(
		TerrainStreamer.freed(Vector2(0.0, 2560.0), CAM, 16, 2),
		"16-m-Kachel auf Stufe 2 geht 2560 m."
	)
	assert_false(
		TerrainStreamer.freed(Vector2(0.0, 2304.0), CAM, 16, 2),
		"16-m-Kachel auf Stufe 2 bleibt 2304 m."
	)
	assert_true(TerrainStreamer.freed(CAM, CAM, 64, 0), "der Schritt 64 wird nicht freigegeben")


## Die Zell-Zahl der groben Mesh ist gemessen; die Eckpunkte sind die gemessene Zahl.
func test_area_cells_and_build_area() -> void:
	var span := float(_field.size - 1) * _field.cell
	var to := _field.origin + Vector2(span, span)
	var cells := TerrainMesher.area_cells(_field.origin, to, TerrainStreamer.COARSE_STEP)
	assert_eq(cells, Vector2i(125, 125), "Zell-Zahl der groben Mesh ist nicht 125 x 125.")
	assert_eq(6 * cells.x * cells.y, 93750, "erwartete Eckpunkt-Zahl ist nicht 93750")
	var coarse := _area(TerrainStreamer.COARSE_DROP)
	assert_eq(coarse.verts.size(), COARSE_VERTS, "Eckpunkte der groben Mesh.")
	assert_eq(coarse.normals.size(), COARSE_VERTS, "Normalen der groben Mesh.")
	assert_eq(coarse.colors.size(), COARSE_VERTS, "Farben der groben Mesh.")
	assert_eq(93750 - coarse.verts.size(), 600, "zerfallene Flächen der groben Mesh.")
	var wrong := 0
	var min_x := 1e30
	var max_x := -1e30
	for vert: Vector3 in coarse.verts:
		min_x = minf(min_x, vert.x)
		max_x = maxf(max_x, vert.x)
		var want: float = _field.world_y(vert.x, vert.z) - TerrainStreamer.COARSE_DROP
		if absf(vert.y - want) > 0.0001:
			wrong += 1
	assert_eq(wrong, 0, "Höhen der groben Mesh ohne Drop: %d." % wrong)
	assert_eq(min_x, -5000.0, "die grobe Mesh reicht nicht bis -5000 in x")
	assert_eq(max_x, 5000.0, "die grobe Mesh reicht nicht bis 5000 in x")


## Der Knoten legt genau eine horizon-Mesh an und ihre Höhen liegen 2 m unter dem Terrain.
func test_horizon_is_below_tiles() -> void:
	var streamer := TerrainStreamer.new()
	streamer.setup(_field, _uses)
	var children: Array[Node] = streamer.get_children()
	assert_eq(children.size(), 1, "mehr als eine Mesh der horizon")
	var placed: MeshInstance3D = children[0] as MeshInstance3D
	assert_eq(placed.name, &"Horizon", "die horizon-Mesh hat nicht den Namen Horizon")
	var mesh: ArrayMesh = placed.mesh as ArrayMesh
	assert_true(mesh != null, "die horizon-Mesh fehlt")
	var arrays: Array = mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	assert_eq(verts.size(), COARSE_VERTS, "die horizon-Mesh hat nicht die gemessene Eckpunkt-Zahl")
	var at := Vector2(2360.0, 2360.0)
	var ground := _field.world_y(at.x, at.y)
	var coarse_y := _y_of(_area(TerrainStreamer.COARSE_DROP), at.x, at.y)
	assert_almost_eq(coarse_y, ground - TerrainStreamer.COARSE_DROP, 0.0001, "kein 2 m Drop")
	var tile := _tile(Vector2(2304.0, 2304.0), 16)
	var tile_y := _y_of(tile, 2352.0, 2352.0)
	assert_almost_eq(
		tile_y, _field.world_y(2352.0, 2352.0), 0.0001, "die Kachel hat nicht die Terrainhöhe"
	)
	assert_true(coarse_y < tile_y, "die grobe Mesh liegt nicht unter der Kachel")
	streamer.free()
