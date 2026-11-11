extends "res://tests/test_case.gd"
## Beispieltest – zeigt das Muster für alle weiteren Tests.

const Palette := preload("res://src/core/neon_palette.gd")


func test_hdr_scales_rgb_but_keeps_alpha() -> void:
	var result: Color = Palette.hdr(Color(0.5, 0.25, 1.0, 0.8), 2.0)
	assert_almost_eq(result.r, 1.0)
	assert_almost_eq(result.g, 0.5)
	assert_almost_eq(result.b, 2.0)
	assert_almost_eq(result.a, 0.8)


func test_neon_colors_are_not_empty() -> void:
	assert_true(Palette.NEON_COLORS.size() >= 4, "Mindestens vier Neonfarben erwartet.")


func test_skin_tones_cover_wide_range() -> void:
	assert_eq(Palette.SKIN_TONES.size(), 6)
