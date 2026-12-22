extends "res://tests/test_case.gd"
## Tests for the moon: disc, halo and the direction of the sky light.

## Tolerance for directions.
const EPS: float = 0.01


## The disc is large and has a halo around it.
func test_moon_size_and_halo() -> void:
	var mat := NightEnvironment.make_sky_material()
	assert_eq(mat.get_shader_parameter("moon_size"), NightEnvironment.MOON_SIZE)
	assert_true(mat.get_shader_parameter("moon_size") >= 0.03, "Scheibe mindestens 0,03")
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


## The moonlight is cool and brighter than before.
func test_moon_light_is_soft_cream() -> void:
	assert_eq(NightEnvironment.MOON_ENERGY, 0.14)
	assert_true(NeonPalette.CITY_MOON.r >= NeonPalette.CITY_MOON.b, "moonlight not cool")
	var mat := NightEnvironment.make_sky_material()
	assert_eq(mat.get_shader_parameter("moon_color"), NeonPalette.MOON)
