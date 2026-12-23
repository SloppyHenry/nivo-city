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
