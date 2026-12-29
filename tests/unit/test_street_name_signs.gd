extends "res://tests/test_case.gd"
## Street name signs (card 666): the plate of the model is empty, and each sign shows the name of
## the street it stands beside, in the language of the game, within its plate.


func _plan() -> StreetPlanData:
	var plan := StreetPlanData.new()
	for road: Array in [
		["Hafenstraße", "Harbour Street", Vector3(-80, 0, 0), Vector3(80, 0, 0)],
		["Am Alten Güterbahnhof", "Old Freight Yard", Vector3(0, 0, -80), Vector3(0, 0, 80)],
	]:
		var p := StreetPlanData.Poly.new()
		p.cls = StreetGraph.Class.MAIN
		p.name = road[0]
		p.name_en = road[1]
		p.points = [road[2], road[3]]
		plan.roads.append(p)
	return plan


func _signs() -> Array[Transform3D]:
	return [
		StreetFurniture._placement(Vector3(12, 0, 7), Vector3.BACK),
		StreetFurniture._placement(Vector3(7, 0, 12), Vector3.LEFT),
	]


func test_the_model_has_an_empty_plate() -> void:
	var node := (
		(load("res://assets/models/strasse/strassenschild.glb") as PackedScene).instantiate()
	)
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		for s: int in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s)
			assert_false(mat.resource_name == "vx_neon_22e7ff", "letters in %s" % mi.name)
	node.free()


func test_every_sign_shows_its_own_street() -> void:
	var names := StreetNameSigns.names_beside(_signs(), _plan())
	assert_eq(names[0], PackedStringArray(["Hafenstraße", "Harbour Street"]))
	assert_eq(names[1], PackedStringArray(["Am Alten Güterbahnhof", "Old Freight Yard"]))


func test_names_fit_on_both_sides_of_the_plate() -> void:
	var node := StreetNameSigns.create(_signs(), _plan())
	assert_eq(node.get_child_count(), 4)
	for label: Label3D in node.get_children():
		var size := label.font.get_string_size(
			label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size
		)
		assert_false(label.text.is_empty())
		assert_true(size.x * label.pixel_size <= StreetNameSigns.ROOM.x + 0.001, label.text)
	node.free()


func test_every_street_of_the_city_has_a_name_for_its_signs() -> void:
	var plan := MapPlan.to_plan(MapStore.load_map(MapSource.NEONTAL_DIR), null)
	StreetNames.fill_plan(plan)
	for r: StreetPlanData.Poly in plan.roads:
		assert_false(r.cls >= 0 and (r.name.is_empty() or r.name_en.is_empty()), "road %d" % r.seg)
