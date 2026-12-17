extends "res://tests/test_case.gd"
## Footstep sounds: every ground kind has its files, the ground probe falls
## back to concrete without a city, and each avatar carries its footsteps.


func test_every_kind_has_all_variants() -> void:
	for kind: String in [
		FootSurface.CONCRETE, FootSurface.GRASS, FootSurface.SNOW, FootSurface.WOOD
	]:
		for i: int in Footsteps.VARIANTS:
			var path := SoundPaths.STEPS % [kind, i]
			assert_true(ResourceLoader.exists(path), "missing step sound " + path)


func test_probe_without_city_is_concrete() -> void:
	var probe := FootSurface.new()
	assert_eq(probe.kind_at(Vector3(5.0, 0.0, 5.0)), FootSurface.CONCRETE)
	probe.free()


func test_avatar_has_footsteps() -> void:
	var fig := Avatar.new()
	assert_true(fig.footsteps != null)
	assert_false(fig.motion.is_moving())
	fig.free()
