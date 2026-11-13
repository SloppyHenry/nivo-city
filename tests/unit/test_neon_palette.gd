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


func test_flat_returns_the_color_unchanged_at_energy_one() -> void:
	var back: Color = Palette.flat(Palette.MARKING_WHITE, 1.0)
	assert_almost_eq(back.r, Palette.MARKING_WHITE.r, 0.001, "Energie 1 ist unverändert.")
	assert_almost_eq(back.a, Palette.MARKING_WHITE.a, 0.001, "Alpha bleibt erhalten.")


func test_flat_darkens_below_energy_one() -> void:
	var dim: Color = Palette.flat(Palette.MARKING_WHITE, 0.55)
	assert_true(dim.r < Palette.MARKING_WHITE.r, "Energie 0,55 dunkelt die Farbe.")
	assert_true(dim.r > 0.3, "Weiß bleibt hell, weil im linearen Raum gerechnet wird.")
