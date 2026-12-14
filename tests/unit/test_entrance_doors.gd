extends "res://tests/test_case.gd"
## Sliding entrance door leaves ([EntranceDoors]) of a real shop house.


func test_shop_house_has_leaves() -> void:
	var list: Array = EntranceDoors.parts("haeuser/stadthaus_laden")
	assert_true(not list.is_empty(), "Ladenhaus ohne Türflügel")
	for part: Dictionary in list:
		var slide: Vector3 = part["slide"]
		assert_true(slide.length() > 0.2, "Flügel gleitet nur %.2f m" % slide.length())
		assert_true(absf(slide.y) < 0.001)


func test_opens_near_and_closes_again() -> void:
	var doors := EntranceDoors.new()
	doors.add_for("haeuser/stadthaus_laden", [Transform3D.IDENTITY])
	var leaf: Dictionary = doors._leaves[0]
	var base: Vector3 = (leaf["base"] as Transform3D).origin
	RevolvingDoors.focus = leaf["center"]
	for i: int in 20:
		doors._process(0.1)
	var mi: MeshInstance3D = leaf["node"]
	assert_true(mi.transform.origin.distance_to(base) > 0.2, "Tür geht nicht auf")
	RevolvingDoors.focus = Vector3(INF, INF, INF)
	for i: int in 20:
		doors._process(0.1)
	assert_true(mi.transform.origin.distance_to(base) < 0.001, "Tür geht nicht zu")
	doors.free()
