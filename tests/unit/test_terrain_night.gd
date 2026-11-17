extends "res://tests/test_case.gd"
## Tests für den Gelände-Nachtlook: Nebeldeckel und Material-Parameter.


## fog_amount skaliert die Option und klemmt auf 0..1.
func test_fog_amount_scales_and_clamps() -> void:
	assert_almost_eq(NightEnvironment.fog_amount(0.0), 0.0, 0.0001, "Kein Nebel")
	var expected := 0.2 * NightEnvironment.FOG_AMOUNT_PER_SETTING
	assert_almost_eq(NightEnvironment.fog_amount(0.2), expected, 0.0001, "Faktor")
	assert_eq(NightEnvironment.fog_amount(1.0), 1.0, "Klemmt oben auf 1")
	assert_eq(NightEnvironment.fog_amount(-1.0), 0.0, "Klemmt unten auf 0")


## Das Material trägt die Konstanten und die Palette in den Shader.
func test_material_parameters() -> void:
	var mat := TerrainMaterial.create()
	assert_eq(
		mat.get_shader_parameter("fill_energy"), TerrainMaterial.FILL_ENERGY, "Grundhelligkeit"
	)
	assert_eq(mat.get_shader_parameter("sky_sheen"), TerrainMaterial.SKY_SHEEN, "Himmelslicht")
	assert_eq(mat.get_shader_parameter("moon_sheen"), TerrainMaterial.MOON_SHEEN, "Mond-Schimmer")
	assert_eq(mat.get_shader_parameter("fill_color"), NeonPalette.AMBIENT_SKY, "Füllfarbe")
	assert_eq(mat.get_shader_parameter("contour_color"), NeonPalette.CONTOUR, "Linienfarbe")
	assert_eq(mat.get_shader_parameter("datum"), HeightField.DATUM, "Meereshöhe")


## Alle Leuchtanteile bleiben unter der Glow-Schwelle 0,5 (Gelände soll nicht glühen).
func test_energies_below_glow_threshold() -> void:
	for energy: float in [
		TerrainMaterial.FILL_ENERGY * TerrainMaterial.ALBEDO_GAIN * 0.2,
		TerrainMaterial.SKY_SHEEN,
		TerrainMaterial.MOON_SHEEN,
		TerrainMaterial.SNOW_SHEEN,
	]:
		assert_true(energy < 0.5, "Energie %.2f über der Glow-Schwelle" % energy)


## Das geteilte Material ist eine einzige Instanz.
func test_shared_is_singleton() -> void:
	var first := TerrainMaterial.shared()
	var second := TerrainMaterial.shared()
	assert_true(first == second, "shared() ist geteilt")
