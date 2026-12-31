extends "res://tests/test_case.gd"
## Screens and instruments that move ([LivePicture]).

const PIECES: Array[String] = [
	"kw_leitpult",
	"kw_leitpult_2",
	"kw_kranpult",
	"kw_schaltschrank",
	"kw_notstrom",
	"kw_kuehlpumpe",
	"kw_wasserpumpe",
	"kw_wandtafel",
]


func test_every_moving_picture_is_in_the_game() -> void:
	for motif: String in LivePicture.KINDS:
		var look := load(InteriorPiece.PICTURE_LOOKS % motif) as Material
		var live := LivePicture.of(look) as ShaderMaterial
		assert_true(live != null, motif)
		assert_eq(live.get_shader_parameter(&"kind"), LivePicture.KINDS[motif], motif)
		assert_true(LivePicture.of(look) == live, "%s is made once" % motif)


func test_machines_have_a_moving_screen() -> void:
	for part: String in PIECES:
		var piece := load(InteriorPiece.path(part)) as InteriorPiece
		var moving := 0
		for i: int in piece.extras.size():
			var look := piece.extra_material(i, "")
			if LivePicture.of(look) is ShaderMaterial and not look is ShaderMaterial:
				moving += 1
				var dark := InteriorPiece.without_power(look) as StandardMaterial3D
				assert_false(dark.emission_enabled, "%s without power" % part)
		assert_true(moving > 0, part)


func test_other_looks_stay() -> void:
	var poster := load(InteriorPiece.PICTURE_LOOKS % "kw_schautafel_1") as Material
	assert_true(LivePicture.of(poster) == poster)
	assert_true(LivePicture.of(null) == null)


func test_screens_follow_the_reactor() -> void:
	var look := load(InteriorPiece.PICTURE_LOOKS % "kw_anzeige_1") as Material
	var live := LivePicture.of(look) as ShaderMaterial
	LivePicture.show_power(0.25)
	assert_almost_eq(live.get_shader_parameter(&"power"), 0.25)
	LivePicture.show_power(1.0)
	assert_almost_eq(live.get_shader_parameter(&"power"), 1.0)
