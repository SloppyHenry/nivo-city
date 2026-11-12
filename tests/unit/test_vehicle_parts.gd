extends "res://tests/test_case.gd"
## Tests für VehicleParts (Neon-Auto aus Voxeln).


## Das Auto in einer Karosseriefarbe der Palette.
func _car(body_color: Color) -> VoxelModel:
	return VehicleParts.build(body_color)


## Das Gitter hat die erwartete Größe und das Auto ist gefüllt.
func test_size() -> void:
	var model: VoxelModel = _car(NeonPalette.NEON_PINK)
	assert_eq(model.size, VehicleParts.GRID)
	assert_true(model.count_solid() > 100, "Auto enthält genug Voxel.")


## Scheinwerfer und Rücklichter leuchten mit HDR-Energie.
func test_headlights_and_taillights_emissive() -> void:
	var model: VoxelModel = _car(NeonPalette.NEON_PINK)
	var head: float = model.energy_of(model.get_voxel(Vector3i(1, 3, 19)))
	assert_almost_eq(head, VehicleParts.HEADLIGHT_ENERGY, 0.001, "Scheinwerfer-Energie.")
	var tail: float = model.energy_of(model.get_voxel(Vector3i(1, 3, 0)))
	assert_almost_eq(tail, VehicleParts.TAILLIGHT_ENERGY, 0.001, "Rücklicht-Energie.")
	var color: Color = model.color_of(model.get_voxel(Vector3i(7, 3, 19)))
	assert_eq(color, NeonPalette.HEADLIGHT, "Scheinwerferfarbe.")


## Räder sind Dachfarbe, die Karosserie die abgedunkelte Neonfarbe.
func test_wheels_and_body() -> void:
	var body_color: Color = NeonPalette.NEON_CYAN
	var model: VoxelModel = _car(body_color)
	var wheel_color: Color = model.color_of(model.get_voxel(Vector3i(0, 0, 3)))
	assert_true(model.is_solid(Vector3i(0, 0, 3)), "Radvoxel ist solide.")
	assert_eq(wheel_color, NeonPalette.ROOF, "Radfarbe.")
	var paint: Color = body_color.darkened(VehicleParts.BODY_DARKEN)
	var body: Color = model.color_of(model.get_voxel(Vector3i(4, 2, 10)))
	assert_eq(body, paint, "Karosseriefarbe ist abgedunkelt.")


## Seiten-, Front- und Heckscheiben sind dunkel; das Dach bleibt Karosserie.
func test_windows_dark() -> void:
	var body_color: Color = NeonPalette.NEON_CYAN
	var model: VoxelModel = _car(body_color)
	var paint: Color = body_color.darkened(VehicleParts.BODY_DARKEN)
	var side: Color = model.color_of(model.get_voxel(Vector3i(1, 4, 8)))
	assert_eq(side, NeonPalette.WINDOW_DARK, "Seitenfenster dunkel.")
	var rear: Color = model.color_of(model.get_voxel(Vector3i(4, 4, 5)))
	assert_eq(rear, NeonPalette.WINDOW_DARK, "Heckscheibe dunkel.")
	var roof: Color = model.color_of(model.get_voxel(Vector3i(4, 6, 8)))
	assert_eq(roof, paint, "Dach in Karosseriefarbe.")


## Die Unterbodenleiste leuchtet.
func test_underglow_emissive() -> void:
	var model: VoxelModel = _car(NeonPalette.NEON_GREEN)
	var energy: float = model.energy_of(model.get_voxel(Vector3i(4, 1, 10)))
	assert_true(energy > 0.0, "Unterboden voxel hat HDR-Energie.")


## Das Mesh hat matte Flächen und mindestens eine leuchtende Fläche.
func test_mesh_builds() -> void:
	var mesh: ArrayMesh = VoxelMeshBuilder.build(_car(NeonPalette.NEON_VIOLET))
	assert_true(mesh.get_surface_count() >= 2, "Mesh hat zu wenige Flächen.")


## Derselbe Seed liefert dieselbe Farbe; die Farbe kommt aus der Palette.
func test_random_color_deterministic() -> void:
	var rng_a: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_a.seed = 2026
	var rng_b: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_b.seed = 2026
	var color: Color = VehicleParts.random_color(rng_a)
	assert_eq(color, VehicleParts.random_color(rng_b), "Farbe ist seedgleich.")
	assert_true(NeonPalette.NEON_COLORS.has(color), "Farbe stammt aus NEON_COLORS.")


# Zusammenfassung: sieben Tests prüfen Maße, Lichter, Räder, Fenster,
# Unterbodenleiste, Mesh-Aufbau und die zufällige Farbwahl.
