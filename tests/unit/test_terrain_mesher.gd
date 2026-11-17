extends "res://tests/test_case.gd"
## Tests für TerrainMesher: Eckpunkt-Zahlen, Stadt-Raster, geteilte Kanten,
## Normalen, Farben an gemessenen Punkten, Randstreifen, Mesh.

const MAP_PATH := "res://resources/world/world_map.json"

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


## Die Farbe des Eckpunktes an (x, z); sonst null, dann fehlt der Punkt im Raster.
func _colour_of(tile: TerrainMesher.Tile, x: float, z: float) -> Variant:
	for i: int in range(tile.verts.size()):
		if absf(tile.verts[i].x - x) < 0.01 and absf(tile.verts[i].z - z) < 0.01:
			return tile.colors[i]
	return null


## Die Eckpunkt-Zahl je Schritt ist gemessen: 4 = 26112, 8 = 6912, 16 = 1920, 32 = 576.
func test_vertex_count_matches_build() -> void:
	for step: int in TerrainMesher.STEPS:
		var tile := _tile(Vector2(2000.0, -2000.0), step)
		var wanted := TerrainMesher.vertex_count(step)
		assert_eq(tile.verts.size(), wanted, "Eckpunkte bei Schritt %d." % step)
		assert_eq(tile.normals.size(), wanted, "Normalen bei Schritt %d." % step)
		assert_eq(tile.colors.size(), wanted, "Farben bei Schritt %d." % step)


## Kein Eckpunkt liegt streng innerhalb des Stadt-Rasters ±452; auf der flachen Platte
## ist die Höhe 0 (die Platte reicht bis ±460).
func test_no_vertex_in_grid() -> void:
	var inside := 0
	var plate := 0
	var off_plate := 0
	for ox: int in [-512, -256, 0, 256]:
		for oz: int in [-512, -256, 0, 256]:
			var tile := _tile(Vector2(float(ox), float(oz)), 8)
			for vert: Vector3 in tile.verts:
				if absf(vert.x) < 452.0 and absf(vert.z) < 452.0:
					inside += 1
				if absf(vert.x) <= 460.0 and absf(vert.z) <= 460.0:
					plate += 1
					if absf(vert.y) > 0.0001:
						off_plate += 1
	assert_eq(inside, 0, "Eckpunkte im Stadt-Raster: %d." % inside)
	assert_true(plate > 0, "Keine Eckpunkte auf der flachen Platte: %d." % plate)
	assert_eq(off_plate, 0, "Eckpunkte auf der Platte mit y != 0: %d." % off_plate)


## Die gemeinsame Kante zweier Nachtkacheln hat in beiden Kacheln dieselben Höhen.
func test_neighbour_tiles_share_edge_heights() -> void:
	var small := _tile(Vector2(1024.0, 1024.0), 8)
	var large := _tile(Vector2(1280.0, 1024.0), 32)
	var near := TerrainMesher.heights_along(small, 0, 1280.0)
	var far := TerrainMesher.heights_along(large, 0, 1280.0)
	assert_true(near.size() > 0, "Keine Höhe auf der Kante x = 1280.")
	assert_true(far.size() > 0, "Keine Höhe auf der Kante der großen Kachel.")
	var overlap := 0
	var uneven := 0
	var outside := 0
	for key: int in far.keys():
		if not near.has(key):
			outside += 1
			continue
		overlap += 1
		if absf(float(near[key]) - float(far[key])) > 0.0001:
			uneven += 1
	assert_eq(outside, 0, "Kantenpunkte der großen Kachel fehlen in der kleinen.")
	assert_true(overlap > 0, "Keine überlappenden Kantenpunkte.")
	assert_eq(uneven, 0, "Ungleiche Höhen auf der gemeinsamen Kante: %d." % uneven)


## Alle Normalen zeigen nach oben; auf einer flachen Fläche ist sie genau Vector3.UP.
func test_normals_point_up() -> void:
	var tile := _tile(Vector2(2560.0, -1024.0), 8)
	var down := 0
	var flat := 0
	var flat_up := 0
	for i: int in range(0, tile.normals.size(), 3):
		var normal: Vector3 = tile.normals[i]
		if normal.y <= 0.0:
			down += 1
		var level := absf(tile.verts[i].y - tile.verts[i + 1].y) < 0.0001
		var level2 := absf(tile.verts[i].y - tile.verts[i + 2].y) < 0.0001
		if level and level2:
			flat += 1
			if (
				absf(normal.x) < 0.0001
				and absf(normal.z) < 0.0001
				and absf(normal.y - 1.0) < 0.0001
			):
				flat_up += 1
	assert_eq(down, 0, "Normalen nach unten: %d." % down)
	assert_true(flat > 0, "Keine flache Fläche im Spiegelsee gefunden.")
	assert_eq(flat_up, flat, "Flache Normalen ohne Vector3.UP: %d." % flat_up)


## Die gemessenen Farben: Spiegelsee = Wasser, Felskante = Fels, Gipfel = Schnee.
func test_colours_from_palette_at_measured_points() -> void:
	var lake := _tile(Vector2(2560.0, -1024.0), 8)
	assert_eq(
		_colour_of(lake, 2640.0, -896.0),
		NeonPalette.TERRAIN_COLORS[LandUseMap.Use.WATER],
		"Spiegelsee bei (2640, -896) hat nicht die Wasserfarbe."
	)
	var cliff := _tile(Vector2(-4864.0, -4864.0), 8)
	assert_eq(
		_colour_of(cliff, -4800.0, -4664.0),
		NeonPalette.TERRAIN_ROCK,
		"Fels fehlt an der Westflanke bei (-4800, -4664)."
	)
	var peak := _tile(Vector2(3328.0, -4608.0), 8)
	var snow: Variant = _colour_of(peak, 3416.0, -4400.0)
	assert_true(
		snow is Color and Color(snow).is_equal_approx(NeonPalette.TERRAIN_SNOW),
		"Schnee fehlt bei (3416, -4400)."
	)


## Der Randstreifen reicht 2 m nach außen und seine Höhe kommt aus dem Höhenfeld.
func test_skirt_reaches_outward() -> void:
	var tile := _tile(Vector2(2000.0, -2000.0), 8)
	var wrong := 0
	var min_x := 1e30
	var max_x := -1e30
	var min_z := 1e30
	var max_z := -1e30
	for vert: Vector3 in tile.verts:
		min_x = minf(min_x, vert.x)
		max_x = maxf(max_x, vert.x)
		min_z = minf(min_z, vert.z)
		max_z = maxf(max_z, vert.z)
		if absf(vert.y - _field.world_y(vert.x, vert.z)) > 0.0001:
			wrong += 1
	assert_eq(min_x, 1998.0, "Der Randstreifen fehlt in x-Richtung (innen).")
	assert_eq(max_x, 2258.0, "Der Randstreifen fehlt in x-Richtung (außen).")
	assert_eq(min_z, -2002.0, "Der Randstreifen fehlt in z-Richtung (innen).")
	assert_eq(max_z, -1742.0, "Der Randstreifen fehlt in z-Richtung (außen).")
	assert_eq(wrong, 0, "Höhen des Randstreifens ohne Höhenfeld: %d." % wrong)


## mesh_from liefert eine Surface mit den gesammelten Eckpunkten.
func test_mesh_from_tile_has_one_surface() -> void:
	var tile := _tile(Vector2(2000.0, -2000.0), 16)
	var mesh := TerrainMesher.mesh_from(tile)
	assert_eq(mesh.get_surface_count(), 1, "Mehr als eine Surface.")
	var arrays: Array = mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	assert_eq(verts.size(), tile.verts.size(), "Eckpunkte im Mesh fehlen.")
	assert_true(mesh.surface_get_material(0) is ShaderMaterial, "Material fehlt.")


## Jedes Dreieck läuft von oben gesehen im Uhrzeigersinn (Godots Vorderseite):
## sonst verwirft cull_back im Gelände-Shader den ganzen Boden.
func test_faces_wind_clockwise_from_above() -> void:
	var tile := _tile(Vector2(2560.0, -1024.0), 8)
	var wrong := 0
	for i: int in range(0, tile.verts.size(), 3):
		var a: Vector3 = tile.verts[i]
		var cross := (tile.verts[i + 1] - a).cross(tile.verts[i + 2] - a)
		if cross.y >= 0.0:
			wrong += 1
	assert_eq(wrong, 0, "Dreiecke gegen den Uhrzeigersinn: %d." % wrong)
