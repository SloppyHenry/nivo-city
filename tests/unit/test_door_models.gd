extends "res://tests/test_case.gd"
## Door leaves, frames and elevator parts inside: authored houses, bought homes, generated ones.

const HOTEL := "bahnhofsviertel/hotel_komet"
const POST := "oeffentlich/post"
const FLAT := "hochhaeuser/h@3,4#5.1"

var _nodes: Array[Node] = []


func after_each() -> void:
	for node: Node in _nodes:
		node.free()
	_nodes.clear()


func _in_tree(node: Node3D) -> Node3D:
	(Engine.get_main_loop() as SceneTree).root.add_child(node)
	_nodes.append(node)
	return node


func _model(key: String) -> InteriorModel:
	var scene := load(BuildingAssets.path(key)) as PackedScene
	return InteriorModel.from_scene(key, scene, InteriorCatalog.load_file().entry(key))


func test_frame_fits_the_opening() -> void:
	for width: float in [0.9, 1.4, 3.0]:
		var node := DoorModels.frame(width, 2.45, 0.1)
		var left := DoorModels.part(node, "_pfosten_l")
		var right := DoorModels.part(node, "_pfosten_r")
		assert_almost_eq(right.position.x - left.position.x, width, 0.001)
		var gap := width
		for post: MeshInstance3D in [left, right]:
			var box := post.transform * post.mesh.get_aabb()
			assert_true(box.position.y < 0.02, "stands on the floor")
			assert_true(box.end.y > 2.45, "covers the joint at the top")
			gap = minf(gap, absf(box.end.x if post == left else box.position.x) * 2.0)
		assert_true(gap > width - 0.15, "the way stays free")
		node.free()


func test_stair_door_shows_its_floor() -> void:
	var root := _in_tree(Node3D.new())
	InteriorLeaves.hang(_model(HOTEL), 3, root)
	var leaf := root.get_node(InteriorLeaves.NODE_NAME + "/hotel_komet_tuer_treppe_e3")
	var plates := leaf.find_children("*", "Label3D", true, false)
	assert_eq(plates.size(), 2, "on both sides")
	for plate: Node in plates:
		assert_eq((plate as Label3D).text, "3")


func test_flat_door_carries_its_number_on_the_hallway_side() -> void:
	var m := _model(HOTEL)
	var root := _in_tree(Node3D.new())
	InteriorLeaves.hang(m, 3, root)
	for d: Dictionary in FlatDoors.of(m, 3):
		var id := FlatDoors.node_name("3.%d" % int(d["nr"]))
		var leaf := root.get_node(InteriorLeaves.NODE_NAME + "/" + id) as InteriorLeaf
		var plate := leaf.find_children("*", "Label3D", true, false)[0] as Label3D
		var out := (plate.basis * Vector3.BACK).normalized()
		assert_true(out.dot(d["rein"]) < -0.9, id)


func test_post_office_has_a_room_before_the_stairs() -> void:
	var names := _model(POST).leaves.map(func(l: Dictionary) -> String: return l["name"])
	for id: String in ["post_tuer_treppe_e0", "post_tuer_e0_schalter", "post_tuer_e0_sortierung"]:
		assert_true(names.has(id), id)


func test_lift_parts_stay_out_of_the_near_stage() -> void:
	var root := (load(BuildingAssets.path(HOTEL)) as PackedScene).instantiate() as Node3D
	var names := InteriorLeaves.names(root)
	for id: String in ["kabine_1", "lifttuer_e0_1_l", "liftanzeige_1", "liftruf_1"]:
		assert_true(names.has("hotel_komet_" + id), id)
	root.free()


func test_doors_of_a_bought_flat_open_for_others_too() -> void:
	var room := _in_tree(InteriorRoom.new()) as InteriorRoom
	var entry := InteriorFlatModel.entry_for(FLAT, Vector2(9, 9))
	var m := InteriorFlatModel.for_flat("wohnung:" + FLAT, entry)
	room.model = m
	FlatRoomDoors.hang(room)
	var holder := room.get_node(FlatRoomDoors.NODE_NAME)
	assert_eq(holder.get_child_count(), (m.plan["openings"] as Array).size())
	var leaves := holder.find_children("*", "InteriorLeaf", true, false)
	assert_true(leaves.size() > 0)
	assert_eq(holder.find_children("*", "CollisionShape3D", true, false).size(), 0, "never block")
	var leaf := leaves[0] as InteriorLeaf
	var before := RevolvingDoors.focus
	RevolvingDoors.focus = Vector3.INF
	var middle := leaf.to_global(leaf._middle)
	RevolvingDoors.others = PackedVector3Array([middle + Vector3(0, 0, 1.0)])
	leaf._process(0.0)
	assert_true(leaf.is_open)
	RevolvingDoors.others = PackedVector3Array()
	leaf._process(0.0)
	assert_false(leaf.is_open)
	RevolvingDoors.focus = before


## Newer houses name inner doors after any room: they count if they have an angle, unless an
## entrance names them. A vehicle keeps its doors.
func test_inner_doors_of_any_room_are_leaves() -> void:
	var angle := {"oeffnen_grad": 90}
	var root := _house(
		{
			"h_tuer_e2_labor_1": angle,
			"h_tuer_dach": angle,
			"h_tuer_zelle_1": angle,
			"h_tuer_1": angle,
			"h_griff_tuer_e2_labor_1": angle,
			"h_tuer_e1_wohnen_l": {},
			"h_tuer_eingang_l": angle,
			"h_tuer_eingang_l_2": angle,
		}
	)
	(root.get_node("h_tuer_eingang_l_2") as Node3D).position = Vector3(3, 6.25, -4.8)
	var floors := {}
	for leaf: Dictionary in InteriorLeaves.read(root):
		floors[leaf["name"]] = leaf["etage"]
	assert_eq(floors, {"h_tuer_e2_labor_1": 2, "h_tuer_dach": 3, "h_tuer_zelle_1": 0})
	assert_true(InteriorLeaves._hinged(AABB(Vector3.ZERO, Vector3(1, 2, 0.2))), "at its edge")
	assert_false(InteriorLeaves._hinged(AABB(Vector3(-1.25, 0, 0), Vector3(2.5, 2, 0.2))), "middle")
	root.set_meta(&"extras", {"etagen": 4})
	assert_eq(InteriorLeaves.read(root).size(), 0, "entrances unknown")
	root.set_meta(&"extras", {})
	assert_eq(InteriorLeaves.read(root).size(), 0, "no house")
	root.free()


## Leaves never block, so one that can't swing would be walked through while it looks shut.
func test_a_leaf_without_room_to_swing_stays_in_the_house() -> void:
	var shut := {"oeffnen_grad": 0}
	var root := _house({"h_tuer_dach": shut, "h_tuer_treppe_e1": shut, "h_tuer_treppe_e2": {}})
	var found: Array = InteriorLeaves.read(root).map(
		func(leaf: Dictionary) -> String: return leaf["name"]
	)
	assert_eq(found, ["h_tuer_treppe_e2"])
	root.free()


## An outer door taken for an inner one leaves a hole in the facade: no model may have any.
func test_no_outer_portal_counts_as_an_inner_door() -> void:
	var portal := RegEx.create_from_string("_tuer_(?:\\w*portal|(?:haupt)?eingang)")
	var checked := 0
	var bad: PackedStringArray = []
	for dir: String in DirAccess.get_directories_at(BuildingAssets.MODELS_DIR):
		for file: String in DirAccess.get_files_at(BuildingAssets.MODELS_DIR + dir):
			if not file.ends_with(".glb"):
				continue
			var root := _outline(BuildingAssets.MODELS_DIR + dir + "/" + file)
			if root == null:
				continue
			checked += 1
			for leaf: Dictionary in InteriorLeaves.read(root):
				if portal.search(str(leaf["name"])) != null:
					bad.append(dir + "/" + str(leaf["name"]))
			root.free()
	assert_true(checked > 200, "models with doors: %d" % checked)
	assert_eq(bad, PackedStringArray())
	var bank := _outline(BuildingAssets.MODELS_DIR + "bahnhofsviertel/pfandhaus.glb")
	assert_true(InteriorLeaves.names(bank).has("pfandhaus_tuer_e0_laden"), "inner doors are found")
	bank.free()
	for key: String in ["koeln_kirchen/st_gereon", "bonn_wahrzeichen_p2/beethovenhalle"]:
		var root := _outline(BuildingAssets.MODELS_DIR + key + ".glb")
		assert_eq(InteriorLeaves.read(root).size(), 0, key)
		root.free()


## The doors of a GLB as boxes, read from its glTF JSON only; null if it has none.
func _outline(path: String) -> Node3D:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_32() != 0x46546C67:
		return null
	file.seek(12)
	var data: Dictionary = JSON.parse_string(
		file.get_buffer(file.get_32() + 4).slice(4).get_string_from_utf8()
	)
	var root := Node3D.new()
	for n: Dictionary in data.get("nodes", []):
		var extras: Dictionary = n.get("extras", {})
		if extras.has("etagen") or extras.has("raeume") or extras.has("eingaenge_json"):
			root.set_meta(&"extras", extras)
		if not n.has("mesh") or not str(n.get("name", "")).contains("_tuer_"):
			continue
		var box := AABB()
		for prim: Dictionary in data["meshes"][int(n["mesh"])]["primitives"]:
			var acc: Dictionary = data["accessors"][int(prim["attributes"]["POSITION"])]
			var lo := _vec(acc["min"])
			var part := AABB(lo, _vec(acc["max"]) - lo)
			box = box.merge(part) if box.has_surface() else part
		var mi := MeshInstance3D.new()
		mi.name = str(n["name"])
		mi.mesh = _filling(box)
		mi.position = _vec(n.get("translation", [0, 0, 0]))
		mi.set_meta(&"extras", extras)
		root.add_child(mi)
	if root.get_child_count() == 0:
		root.free()
		return null
	return root


## A mesh that fills [param box] (its corners are enough here); the hinge is the origin.
static func _filling(box: AABB) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([box.position, box.end])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_POINTS, arrays)
	return mesh


static func _vec(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


## A house of four floors with one entrance (`tuer_1`) and a small box per name in [param parts].
func _house(parts: Dictionary) -> Node3D:
	var root := Node3D.new()
	var door := '[{"x": 0, "y": 5, "z": 0, "richtung": [0, 1, 0], "tueren": ["tuer_1"]}]'
	var extras := {"etagen": 4, "etagenhoehe_m": 3.0, "eingaenge_json": door}
	root.set_meta(&"extras", extras)
	for id: String in parts:
		var mi := MeshInstance3D.new()
		mi.name = id
		mi.mesh = _filling(AABB(Vector3.ZERO, Vector3(1, 2, 0.2)))
		mi.set_meta(&"extras", parts[id])
		mi.position.y = 12.25 if id == "h_tuer_dach" else 0.25
		root.add_child(mi)
	return root
