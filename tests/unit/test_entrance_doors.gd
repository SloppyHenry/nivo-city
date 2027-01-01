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
	assert_true((leaf["node"] as MeshInstance3D).transform.origin == base, "opens without a room")
	OpenRooms.put(Vector3.ZERO)
	for i: int in 20:
		doors._process(0.1)
	var mi: MeshInstance3D = leaf["node"]
	assert_true(mi.transform.origin.distance_to(base) > 0.2, "Tür geht nicht auf")
	OpenRooms.drop(Vector3.ZERO)
	RevolvingDoors.focus = Vector3(INF, INF, INF)
	for i: int in 20:
		doors._process(0.1)
	assert_true(mi.transform.origin.distance_to(base) < 0.001, "Tür geht nicht zu")
	doors.free()


## A house that is bought whole has no rooms behind its door: it must not open onto the street
## behind the house.
func test_door_without_rooms_behind_stays_shut() -> void:
	# Any of them: more and more of these houses get rooms one walks into.
	var shut := ""
	for key: String in BuildingMeta.keys():
		if HouseDoors.stays_shut(key) and not EntranceDoors.parts(key).is_empty():
			shut = key
			break
	assert_true(not shut.is_empty(), "no house is bought whole any more")
	assert_true(not HouseDoors.stays_shut("haeuser/stadthaus_laden"))
	var city := Node3D.new()
	BuildingBatch._add_leaves(city, "Tuer", shut, [Transform3D.IDENTITY])
	assert_true(city.has_node("Tuer"), "leaf is there")
	assert_true(not city.has_node(NodePath(DoorWatch.NODE_NAME)), "nobody wakes it")
	city.free()
