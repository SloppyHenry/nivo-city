extends "res://tests/test_case.gd"
## Tests für HeightField: kartierte Höhenpunkte, flaches Stadt-Raster, Normalalen, Klemmen.

const FIELD := preload("res://src/world/terrain/height_field.gd")
const MAP_PATH := "res://resources/world/world_map.json"
const GRID_HALF := 452.0
const RANDOM_POINTS := 50


## Das gelieferte Höhenfeld der echten Karte (shared, nur gelesen).
func _field() -> HeightField:
	return FIELD.load_file(MAP_PATH)


## Jeder benannte Punkt aus height_checks passt auf ±0.5 m.
func test_height_checks_match() -> void:
	var field: HeightField = _field()
	assert_true(field != null, "Höhenfeld konnte nicht geladen werden.")
	var points := _height_checks()
	assert_eq(points.size(), 12)
	for entry: Dictionary in points:
		var pos: Array = entry["pos"]
		var name: String = String(entry["name"])
		var got: float = field.height_at(float(pos[0]), float(pos[1]))
		assert_almost_eq(got, float(entry["height"]), 0.5, "Punkt %s." % name)


## Auf dem Stadt-Raster ist world_y exakt 0 – das Datum liegt dort.
func test_world_y_zero_on_grid() -> void:
	var field: HeightField = _field()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i: int in RANDOM_POINTS:
		var x: float = rng.randf_range(-GRID_HALF, GRID_HALF)
		var z: float = rng.randf_range(-GRID_HALF, GRID_HALF)
		assert_almost_eq(field.world_y(x, z), 0.0, 0.001, "Welt-Y bei (%.0f, %.0f)." % [x, z])


## Auf flachem Gelände ist die Normalale genau Vector3.UP.
func test_normal_on_grid_is_up() -> void:
	var field: HeightField = _field()
	for spot: Vector2 in [Vector2.ZERO, Vector2(300.0, -300.0), Vector2(-440.0, 440.0)]:
		var normal := field.normal_at(spot.x, spot.y)
		assert_almost_eq(normal.x, 0.0, 0.001, "X-Achse bei (%.0f, %.0f)." % [spot.x, spot.y])
		assert_almost_eq(normal.y, 1.0, 0.001, "Y-Achse bei (%.0f, %.0f)." % [spot.x, spot.y])
		assert_almost_eq(normal.z, 0.0, 0.001, "Z-Achse bei (%.0f, %.0f)." % [spot.x, spot.y])


## Außerhalb der Karte wird an den Rand geklemmt, nicht abgestürzt.
func test_clamped_outside_map() -> void:
	var field: HeightField = _field()
	assert_eq(field.height_at(-5100.0, -5100.0), field.height_at(-5000.0, -5000.0))
	assert_eq(field.height_at(6000.0, 200.0), field.height_at(5000.0, 200.0))


## Die height_checks aus dem Karten-JSON.
func _height_checks() -> Array:
	var text := FileAccess.open(MAP_PATH, FileAccess.READ).get_as_text()
	var parsed: Variant = JSON.parse_string(text)
	var checks: Array = parsed["height_checks"]
	return checks
