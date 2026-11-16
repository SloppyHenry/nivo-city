extends "res://tests/test_case.gd"
## Tests für den Mond: Scheibe, Hof und die Richtung des Himmelslichts.

## Toleranz für Richtungen.
const EPS: float = 0.01


## Die Scheibe ist groer und hat einen Hof um sich herum.
func test_moon_size_and_halo() -> void:
	var mat := NightEnvironment.make_sky_material()
	assert_eq(mat.get_shader_parameter("moon_size"), NightEnvironment.MOON_SIZE)
	assert_true(mat.get_shader_parameter("moon_size") >= 0.05, "Scheibe groer als 0,05")
	assert_eq(mat.get_shader_parameter("moon_halo"), NightEnvironment.MOON_HALO)


## Die Scheibe steht genau in [constant NightEnvironment.MOON_DIRECTION].
func test_moon_direction_follows_constant() -> void:
	var mat := NightEnvironment.make_sky_material()
	var in_shader: Vector3 = mat.get_shader_parameter("moon_direction") as Vector3
	assert_almost_eq(
		NightEnvironment.MOON_DIRECTION.normalized().dot(in_shader),
		1.0,
		EPS,
		"Scheibe und Licht zeigen auf denselben Punkt"
	)


## Das Mondlicht ist kal und heller als vor C5.
func test_moon_light_is_cool_and_bright() -> void:
	assert_eq(NightEnvironment.MOON_ENERGY, 0.45)
	var mat := NightEnvironment.make_sky_material()
	assert_eq(mat.get_shader_parameter("moon_color"), NeonPalette.MOON)
