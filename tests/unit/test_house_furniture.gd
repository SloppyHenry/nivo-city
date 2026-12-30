extends "res://tests/test_case.gd"
## Furniture that houses bring as a list ([HouseList], [HouseFurniture]).

const LIST := {
	"teile": ["stuhl_holz", "esstisch_rund", "gibt_es_nicht"],
	"orte":
	[
		[0, 0, 1.0, 2.0, 0.25, 90],
		[0, 0, 1.5, 2.0, 0.25, 0],
		[0, 0, 30.0, 2.0, 0.25, 0],
		[1, 1, 1.0, 2.0, 3.25, 0],
		[2, 0, 1.0, 1.0, 0.25, 0],
		[0, -1, 1.0, 1.0, -2.75, 0],
		[1, 0, 2.0, 2.0, 0.25, 0, "motiv_a"],
		[7, 0, 0, 0, 0, 0],
		[0, 0],
	]
}


func _groups() -> Array[Dictionary]:
	return HouseList.read({HouseList.EXTRA: JSON.stringify(LIST)})


func test_places_are_sorted_by_piece_floor_and_cell() -> void:
	var groups := _groups()
	assert_eq(groups.size(), 6, "two far apart chairs are two groups, bad entries none")
	var first: Array[Transform3D] = groups[0]["xfs"]
	assert_eq(first.size(), 2)
	assert_true(first[0].origin.is_equal_approx(Vector3(1.0, 0.25, -2.0)), "Blender y is -z")
	var front := first[0].basis * Vector3.FORWARD
	assert_true(front.is_equal_approx(Vector3.LEFT), "90 degrees turn counter-clockwise")


func test_motif_stays_with_its_pieces() -> void:
	var motifs := _groups().map(func(g: Dictionary) -> String: return g["motiv"])
	assert_eq(motifs.count("motiv_a"), 1)


func test_floors() -> void:
	var groups := _groups()
	assert_eq(HouseList.on_floor(groups, 1, false).size(), 1)
	assert_eq(HouseList.on_floor(groups, 0, false).size(), 5, "cellar with the ground floor")
	assert_eq(HouseList.on_floor(groups, 0, true).size(), 6)


func test_houses_without_a_list_or_with_the_old_one() -> void:
	assert_eq(HouseList.read({}).size(), 0)
	assert_eq(HouseList.read({HouseList.EXTRA: '[{"asset": "a", "teil": "b"}]'}).size(), 0)


func test_hangs_pieces_with_collision_and_skips_missing_ones() -> void:
	var parent := Node3D.new()
	var node := HouseFurniture.hang(HouseList.on_floor(_groups(), 0, false), parent)
	assert_eq(node.waiting(), 4, "the unknown piece is left out")
	var end := Time.get_ticks_msec() + 20000
	while node.waiting() > 0 and Time.get_ticks_msec() < end:
		node.step(100000)
		OS.delay_msec(2)
	assert_eq(node.waiting(), 0)
	assert_eq(node.hung, 4)
	assert_eq(node.find_children("*", "StaticBody3D", true, false).size(), 4)
	assert_true(node.triangles > 0)
	parent.free()


func test_street_things_block_with_their_outline() -> void:
	var lamp := HouseFurniture.outline("strassenlaterne")
	assert_eq(lamp.size(), 1)
	assert_true(lamp[0].size.x < 0.3, "only the pole, not the arm")
	var barrier := HouseFurniture.outline("parkschranke")
	assert_eq(barrier.size(), 2, "box and foot, not the bar")
	assert_true(barrier[0].merge(barrier[1]).end.x < 1.0)
	assert_eq(HouseFurniture.outline("stuhl_holz").size(), 0)


func test_a_bowling_lane_can_be_walked_on() -> void:
	for part: String in PieceBlocks.BOXES:
		var piece := load(InteriorPiece.path(part)) as InteriorPiece
		var boxes := PieceBlocks.of(part)
		for box: AABB in boxes:
			assert_true(piece.box.grow(0.06).encloses(box), "%s: %s sticks out" % [part, box])
		assert_true(_blocked(boxes, 0.0, -19.0), "machine")
		assert_true(_blocked(boxes, 0.8, 2.0), "ball return")
		assert_true(_blocked(boxes, 0.7, 5.25), "desk")
		for z: float in [-10.0, 0.0, 2.0, 3.5]:
			assert_true(not _blocked(boxes, 0.0, z), "%s: run-up and lane at %s" % [part, z])
		for x: float in [-0.9, 0.0, 0.9]:
			assert_true(not _blocked(boxes, x, 4.3), "%s: aisle across the lanes" % part)
		for z: float in [5.8, 6.8]:
			assert_true(not _blocked(boxes, 0.65, z), "%s: way in from behind" % part)
		assert_true(_blocked(boxes, -0.5, 6.8), "back bench")
	assert_eq(PieceBlocks.of("billardtisch").size(), 0)


## Whether a figure bumps into one of [param boxes] at x, z.
static func _blocked(boxes: Array[AABB], x: float, z: float) -> bool:
	return boxes.any(func(b: AABB) -> bool: return b.has_point(Vector3(x, 0.4, z)))


func test_lamps_on_the_ceiling_do_not_block_and_few_are_lit() -> void:
	var lamp := load(InteriorPiece.path("deckenleuchte_teller")) as InteriorPiece
	assert_true(lamp.is_mounted() and not lamp.is_solid())
	assert_true(lamp.box.end.y < 0.05 and lamp.box.position.y < -0.05, "hangs down")
	var row := range(6).map(func(i: int) -> Array: return [0, 0, i * 1.0, 0.0, 2.75, 0])
	var list := {"teile": ["deckenleuchte_teller"], "orte": row}
	var parent := Node3D.new()
	var node := _hang_all(HouseList.read({HouseList.EXTRA: JSON.stringify(list)}), parent, [])
	assert_eq(node.find_children("*", "OmniLight3D", true, false).size(), 2, "one per 4 m")
	assert_eq(node.find_children("*", "StaticBody3D", true, false).size(), 0)
	var own := [{"pos": Vector3(2.5, 2.4, 0)}]
	node = _hang_all(HouseList.read({HouseList.EXTRA: JSON.stringify(list)}), parent, own)
	assert_eq(node.find_children("*", "OmniLight3D", true, false).size(), 0, "the house has one")
	parent.free()


func test_parts_that_are_off_are_left_out() -> void:
	var root := Node3D.new()
	root.name = "herd"
	root.set_meta(&"extras", {"schaltteile_json": '{"ofen_an": {"standard_an": false}}'})
	for part: String in ["herd_koerper", "herd_platte_1", "herd_ofen_an"]:
		var mi := MeshInstance3D.new()
		mi.name = part
		mi.mesh = BoxMesh.new()
		(mi.mesh as BoxMesh).material = StandardMaterial3D.new()
		root.add_child(mi)
	root.get_child(1).set_meta(&"extras", {"standard_an": false})
	assert_eq(PieceMaker.make(root).triangles, 12, "only the body")
	root.free()


func test_frames_show_the_picture_of_their_place() -> void:
	var frame := StandardMaterial3D.new()
	frame.resource_name = InteriorPiece.PICTURE + "gibt_es_nicht"
	assert_eq(InteriorPiece._picture(frame, ""), frame, "no such picture yet")
	assert_true(InteriorPiece._picture(frame, "film_neonfalken").albedo_texture != null)
	assert_true(InteriorPiece._picture(frame, "deckel_acht").albedo_texture != null)


## A piece the game lacks is left out without a word: a bakery would have no counter.
func test_houses_list_only_pieces_the_game_has() -> void:
	var missing := {}
	var lists := 0
	for dir: String in DirAccess.get_directories_at(BuildingAssets.MODELS_DIR):
		for file: String in DirAccess.get_files_at(BuildingAssets.MODELS_DIR + dir):
			if file.get_extension() != "glb":
				continue
			var groups := HouseList.read(_root_extras(BuildingAssets.MODELS_DIR + dir + "/" + file))
			lists += int(not groups.is_empty())
			for g: Dictionary in groups:
				if not InteriorPiece.exists(str(g["teil"])):
					missing[dir + "/" + file.get_basename() + ": " + str(g["teil"])] = true
	assert_true(lists > 0, "houses with a list: %d" % lists)
	assert_eq(missing.keys(), [])


## Extras of the node with the list, read from the glTF JSON only; {} if there is none.
static func _root_extras(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_32() != 0x46546C67:
		return {}
	file.seek(12)
	var text := file.get_buffer(file.get_32() + 4).slice(4).get_string_from_utf8()
	if not text.contains(HouseList.EXTRA):
		return {}
	for n: Dictionary in (JSON.parse_string(text) as Dictionary).get("nodes", []):
		if (n.get("extras", {}) as Dictionary).has(HouseList.EXTRA):
			return n["extras"]
	return {}


func _hang_all(groups: Array, parent: Node3D, lights: Array) -> HouseFurniture:
	var node := HouseFurniture.hang(groups, parent, lights)
	var end := Time.get_ticks_msec() + 20000
	while node.waiting() > 0 and Time.get_ticks_msec() < end:
		node.step(100000)
		OS.delay_msec(2)
	return node


func test_nothing_to_hang() -> void:
	var parent := Node3D.new()
	assert_true(HouseFurniture.hang([], parent) == null)
	parent.free()


func test_every_piece_of_the_game_is_prepared() -> void:
	var missing: PackedStringArray = []
	var old: PackedStringArray = []
	var all := PieceSources.all()
	for part: String in all:
		if not InteriorPiece.exists(part):
			missing.append(part)
		elif (
			(load(InteriorPiece.path(part)) as InteriorPiece).source
			!= FileAccess.get_md5(all[part])
		):
			old.append(part)
	assert_eq(", ".join(missing), "", "run tools/dev/innenraum/moebel_backen.gd")
	assert_eq(", ".join(old), "", "run tools/dev/innenraum/moebel_backen.gd")


func test_closed_large_pieces_hide_what_is_behind_them_while_they_are_drawn() -> void:
	var piece := _board(1.0)
	var hidden := PieceOccluder.corners(piece)
	assert_eq(hidden.size(), 6, "both triangles of the board")
	assert_eq(PieceOccluder.corners(_board(0.6)).size(), 0, "open shelves hide nothing")
	var parent := Node3D.new()
	var xfs: Array[Transform3D] = [Transform3D(Basis(), Vector3(5, 0, 0))]
	var nodes := PieceOccluder.hang(hidden, piece.box, xfs, 60.0, parent)
	assert_eq(nodes.size(), 1)
	nodes[0].look(Vector3(5, 1, 50))
	assert_true(nodes[0].visible)
	nodes[0].look(Vector3(5, 1, 58))
	assert_true(not nodes[0].visible, "the piece itself is about to vanish")
	parent.free()


## Board 2 m wide and high in bounds of that size, of which it closes [param share].
func _board(share: float) -> InteriorPiece:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var w := 2.0 * share
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array(
		[
			Vector3.ZERO,
			Vector3(w, 0, 0),
			Vector3(w, 2, 0),
			Vector3.ZERO,
			Vector3(w, 2, 0),
			Vector3(0, 2, 0)
		]
	)
	var piece := InteriorPiece.new()
	piece.near = ArrayMesh.new()
	piece.near.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	piece.box = AABB(Vector3.ZERO, Vector3(2, 2, 0.1))
	return piece


func test_the_game_knows_what_its_pieces_hide() -> void:
	var table := PieceHides.table()
	assert_true(table.corners.size() > 0)
	for part: String in table.corners:
		if not InteriorPiece.exists(part):
			continue
		var piece := load(InteriorPiece.path(part)) as InteriorPiece
		var hides := PieceOccluder.corners(piece)
		assert_eq(table.of(part, piece), hides, "%s: moebel_backen.gd verdecker" % part)
