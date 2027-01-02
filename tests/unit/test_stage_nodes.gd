extends "res://tests/test_case.gd"
## Coarser stages are told from houses whose own name ends with `_mitte` or `_fern`.


func _model(house: String, parts: Array[String]) -> Node3D:
	var root := Node3D.new()
	root.name = house
	var body := Node3D.new()
	body.name = house
	root.add_child(body)
	for part: String in parts:
		var mi := MeshInstance3D.new()
		mi.name = house + part
		mi.mesh = BoxMesh.new()
		body.add_child(mi)
	return root


func test_house_called_like_a_stage_keeps_its_walls() -> void:
	for house: String in ["haus", "haus_mitte", "haus_fern"]:
		var root := _model(house, ["_aussen", "_mitte", "_fern"])
		var near := GlbFlattener.flatten(root, BuildingAssets.FAR_AND_MID)
		assert_eq(near.surface_get_array_len(0), 24, house + ": only the walls are near")
		for suffix: String in StageNodes.SUFFIXES:
			var stage := GlbFlattener.flatten_suffix(root, suffix)
			assert_eq(stage.surface_get_array_len(0), 24, "%s: one box in %s" % [house, suffix])
		root.free()


## Every model of the game whose key ends like a stage has a near model with a real size.
func test_models_called_like_a_stage_have_a_size() -> void:
	var seen := 0
	for dir: String in DirAccess.get_directories_at(BuildingAssets.MODELS_DIR):
		for f: String in DirAccess.get_files_at(BuildingAssets.MODELS_DIR + dir):
			var name := f.trim_suffix(".glb")
			if not f.ends_with(".glb") or not (name.ends_with("_mitte") or name.ends_with("_fern")):
				continue
			seen += 1
			var key := dir + "/" + name
			var size := BuildingAssets.near_mesh(key).get_aabb().size
			assert_true(size[size.min_axis_index()] > 1.0, "%s: near model is empty" % key)
			assert_true(BuildingAssets.aabb(key).size.y > 1.0, "%s: no height in the table" % key)
	assert_true(seen > 0, "no such model left, test something else")
