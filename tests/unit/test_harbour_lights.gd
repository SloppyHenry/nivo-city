extends "res://tests/test_case.gd"
## The harbour at night ([HarbourLights], [HarbourLamps]).

const QUAY := "hafen/harbor_mod_kai_12m"


func _placed(key: String, x: float, z: float, rot := 0.0) -> GlbPlacement:
	var rect := BuildingAssets.rect(key)
	return BuildingOverrides.to_placement({"key": key, "x": x, "z": z, "rot": rot}, rect)


func test_lamps_on_the_quay_keep_clear_of_the_cranes() -> void:
	var placed: Array[GlbPlacement] = []
	for i: int in 9:
		placed.append(_placed(QUAY, i * 12.0, 0.0))
	var spots := HarbourLamps.quay_spots(placed)
	assert_eq(spots.size(), 3, "on every third module")
	assert_almost_eq((spots[1][0] as Vector3).z, 7.4, 0.01, "at the land side")
	assert_true((spots[1][1] as Vector3).z < -0.9, "arm toward the water")
	placed.append(_placed("hafen/hafenkran", 36.0, 7.0))
	spots = HarbourLamps.quay_spots(placed)
	assert_true(spots.size() >= 6, "closer together where cranes work: %d" % spots.size())
	for s: Array in spots:
		assert_true(absf((s[0] as Vector3).x - 36.0) > 6.0, "beside the crane, not in its legs")


func test_nothing_changes_without_a_harbour() -> void:
	var layout := LampLayout.new()
	layout.add(Vector3.ZERO, Vector3.FORWARD, LampLayout.Kind.OLD)
	var none: Array[GlbPlacement] = []
	var doors := DoorClearance.new()  # build() also takes the ground openings of the loaded map
	var out := HarbourLamps.add_to(layout, doors, StreetGraph.new(), StreetPlanData.new(), none)
	assert_true(out == layout)


func test_cabins_of_the_ships_are_lit() -> void:
	for key: String in HarbourLights.CHAINS:
		var mesh := HarbourLights.panes(key)
		assert_true(mesh.get_surface_count() == 1, key)
		var box := BuildingAssets.aabb(key).grow(0.1)
		assert_true(box.encloses(mesh.get_aabb()), "on the hull of %s" % key)


func test_the_chain_sags_between_the_masts() -> void:
	var line := HarbourLights.bulbs([Vector3.ZERO, Vector3(0, 0, 13)])
	assert_eq(line.size(), 10)
	assert_almost_eq(line[5].y, -0.05 * 13.0, 0.01)
