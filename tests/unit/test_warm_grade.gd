extends "res://tests/test_case.gd"
## Warm look: the color curve keeps the night shadows neutral and turns white
## into cream; the glow tint is the palette color.

const EPS := 0.02


func test_curve_keeps_shadows_and_warms_highlights() -> void:
	var tex := WarmGrade.correction_curve() as GradientTexture1D
	var g: Gradient = tex.gradient
	var dark := g.sample(0.1)
	assert_almost_eq(dark.r, dark.b, EPS, "Schatten neutral (Violett bleibt)")
	var top := g.sample(1.0)
	assert_eq(top, NeonPalette.CITY_GRADE_HIGH, "Weiß wird Creme")
	assert_true(top.r > top.b, "Lichter warm")


func test_glow_tint_uses_palette() -> void:
	var img := WarmGrade.glow_tint().get_image()
	assert_true(
		img.get_pixel(0, 0).is_equal_approx(NeonPalette.CITY_GLOW_TINT), "Tönung aus der Palette"
	)


func test_environment_uses_warm_grade() -> void:
	var node := NightEnvironment.new()
	var env: Environment = node._create_environment()
	node.free()
	assert_true(env.adjustment_color_correction is GradientTexture1D, "Farbkurve gesetzt")
	assert_true(env.glow_map != null, "Glow-Tönung gesetzt")
	assert_almost_eq(env.glow_map_strength, NightEnvironment.GLOW_TINT_STRENGTH, EPS)
