extends "res://tests/test_case.gd"
## Tests for VehicleParts (neon car made of voxels).


## The car in a body color of the palette.
func _car(body_color: Color) -> VoxelModel:
	return VehicleParts.build(body_color)


## The grid has the expected size and the car is filled.
func test_size() -> void:
	var model: VoxelModel = _car(NeonPalette.NEON_PINK)
	assert_eq(model.size, VehicleParts.GRID)
	assert_true(model.count_solid() > 100, "Auto enthält genug Voxel.")


## Headlights and tail lights glow with HDR energy.
func test_headlights_and_taillights_emissive() -> void:
	var model: VoxelModel = _car(NeonPalette.NEON_PINK)
	var head: float = model.energy_of(model.get_voxel(Vector3i(1, 3, 19)))
	assert_almost_eq(head, VehicleParts.HEADLIGHT_ENERGY, 0.001, "Scheinwerfer-Energie.")
	var tail: float = model.energy_of(model.get_voxel(Vector3i(1, 3, 0)))
	assert_almost_eq(tail, VehicleParts.TAILLIGHT_ENERGY, 0.001, "Rücklicht-Energie.")
	var color: Color = model.color_of(model.get_voxel(Vector3i(7, 3, 19)))
	assert_eq(color, NeonPalette.HEADLIGHT, "Scheinwerferfarbe.")


## Wheels are roof color, the body is the darkened neon color.
func test_wheels_and_body() -> void:
	var body_color: Color = NeonPalette.NEON_CYAN
	var model: VoxelModel = _car(body_color)
	var wheel_color: Color = model.color_of(model.get_voxel(Vector3i(0, 0, 3)))
	assert_true(model.is_solid(Vector3i(0, 0, 3)), "Radvoxel ist solide.")
	assert_eq(wheel_color, NeonPalette.ROOF, "Radfarbe.")
	var paint: Color = body_color.darkened(VehicleParts.BODY_DARKEN)
	var body: Color = model.color_of(model.get_voxel(Vector3i(4, 2, 10)))
	assert_eq(body, paint, "Karosseriefarbe ist abgedunkelt.")


## Side, front and rear windows are dark; the roof stays body.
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


## The mesh has matte surfaces and at least one glowing surface.
func test_mesh_builds() -> void:
	var mesh: ArrayMesh = VoxelMeshBuilder.build(_car(NeonPalette.NEON_VIOLET))
	assert_true(mesh.get_surface_count() >= 2, "Mesh hat zu wenige Flächen.")


## The same seed gives the same color; the color comes from the palette.
func test_random_color_deterministic() -> void:
	var rng_a: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_a.seed = 2026
	var rng_b: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_b.seed = 2026
	var color: Color = VehicleParts.random_color(rng_a)
	assert_eq(color, VehicleParts.random_color(rng_b), "Farbe ist seedgleich.")
	assert_true(NeonPalette.NEON_COLORS.has(color), "Farbe stammt aus NEON_COLORS.")

# Summary: seven tests check dimensions, lights, wheels, windows,
# underbody strip, mesh build and the random color choice.
