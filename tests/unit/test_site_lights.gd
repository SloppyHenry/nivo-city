extends "res://tests/test_case.gd"
## Lights of building sites ([SiteLights]).


func _placed(model: String, at: Vector3, turn: float) -> GlbPlacement:
	var out := GlbPlacement.new()
	out.group = "baustelle"
	out.model = model
	out.transform = Transform3D(Basis(Vector3.UP, turn), at)
	return out


func test_models_exist() -> void:
	for key: String in SiteLights.LAMPS.keys() + SiteLights.WARNING.keys():
		assert_true(BuildingAssets.exists(key), key)


func test_flood_lights_join_the_street_lamps() -> void:
	var kit: Array[GlbPlacement] = [
		_placed("baustrahler", Vector3(10, 3, 0), PI), _placed("bagger", Vector3.ZERO, 0.0)
	]
	var budget := LightBudget.new()
	budget.setup([Vector3.ZERO] as Array[Vector3], [Color.WHITE] as Array[Color])
	KitLamps.light(budget, kit)
	assert_eq(budget._sources.size(), 2)
	assert_true(budget._sources[1].is_equal_approx(Vector3(10, 5.0, 2.2)), "in front, turned")
	assert_eq(budget._heights[1], 0.0)
	assert_true(budget._colors[1].r > NeonPalette.LAMP_WARM.r, "brighter than a lantern")
	budget.free()


func test_warning_lamps_stand_on_the_fence() -> void:
	var at := SiteLights.warnings([_placed("bauzaun_leuchte", Vector3(5, 1, 5), 0.0)])
	assert_eq(at.size(), 1)
	assert_true(absf(at[0].y - 3.2) < 0.05, "height")
