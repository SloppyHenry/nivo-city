extends "res://tests/test_case.gd"
## Seats and furniture of the concert arena: the list of the model, blocks of seats, places
## to sit for players.

static var _reader: GDScript = load("res://tools/dev/building_meta_run.gd")


static func _list_of_the_model() -> Dictionary:
	for d: Dictionary in _reader.call(&"gltf_nodes", Arena.MODEL):
		var extras: Variant = d.get("extras")
		if extras is Dictionary and (extras as Dictionary).has(HouseList.EXTRA):
			return extras
	return {}


static func _count(groups: Array[Dictionary]) -> int:
	return groups.reduce(func(n: int, g: Dictionary) -> int: return n + g["xfs"].size(), 0)


func test_the_furniture_list_is_sorted() -> void:
	var extras := _list_of_the_model()
	var list := ArenaFurnishing.of(extras)
	assert_eq(_count(list.seats), 3506)
	assert_eq(_count(list.forecourt), 80, "72 barriers, 8 desks")
	assert_eq(list.trusses.size(), 6)
	var hung := 0
	for row: String in list.trusses:
		var parts: Array[Dictionary] = list.trusses[row]["teile"]
		var hoists := parts.filter(
			func(g: Dictionary) -> bool: return g["teil"] == "technik_kettenzug"
		)
		assert_eq(_count(hoists), 2, row)
		hung += _count(parts)
	var all: Dictionary = JSON.parse_string(extras[HouseList.EXTRA])
	for area: String in list.house:
		hung += _count(list.house[area])
	assert_eq(list.house.size(), 4, "backstage and three floors")
	var sorted := _count(list.seats) + _count(list.forecourt) + hung
	assert_eq(sorted, all["orte"].size(), "nothing gets lost")


func test_seats_come_in_blocks_side_by_side() -> void:
	var blocks := ArenaSeats.blocks(ArenaFurnishing.of(_list_of_the_model()).seats)
	var n := 0
	for part: String in blocks:
		assert_eq(blocks[part].size(), ArenaSeats.BLOCKS)
		for xfs: Array in blocks[part]:
			n += xfs.size()
			for xf: Transform3D in xfs:
				assert_true(xf.origin.distance_to((xfs[0] as Transform3D).origin) < 45.0)
	assert_eq(n, 3506)


func test_places_of_the_file_are_those_of_the_model() -> void:
	var text := str(_reader.call(&"places", Arena.MODEL)["plaetze"])
	var places := BuildingPlaces.seats(Arena.MODEL)
	assert_true(places.size() > 3506, "run tools/dev/arena_plaetze.gd")
	assert_true(places == BuildingPlaces.decode_seats(text), "run tools/dev/arena_plaetze.gd")


func test_seats_near_a_player_are_found_by_square() -> void:
	var venues := NightVenues.new()
	venues.add(Arena.MODEL, Transform3D.IDENTITY)
	var house := venues.list[0]
	var here: Vector3 = house.stands[700]["pos"]
	var close := house.around(here)
	assert_true(HouseSeats.SQUARE_M > NightUse.REACH + NightUse.MAX_SLACK, "squares too small")
	assert_eq(house.open(12.0), 1.0)
	var guests := house.guests(0.0, 12.0, 0.0, PackedInt32Array())
	assert_true(guests.is_empty(), "the hall has an audience of its own")
	assert_true(close.size() < 200, "%d" % close.size())
	for i: int in house.stands.size():
		var p: Vector3 = house.stands[i]["pos"]
		if Vector2(p.x - here.x, p.z - here.z).length() < NightUse.REACH + NightUse.MAX_SLACK:
			assert_true(close.has(i), "stand %d" % i)


func test_seats_can_be_taken_unless_the_player_is_in_a_flat() -> void:
	var venues := NightVenues.new()
	venues.add(Arena.MODEL, Transform3D.IDENTITY)
	var use := NightUse.new()
	var here: Vector3 = venues.list[0].stands[700]["pos"]
	assert_true(use._in_reach(venues.list[0], here).has(700), "in the hall")
	use.elsewhere = func() -> bool: return true
	assert_true(use._in_reach(venues.list[0], here).is_empty(), "in a flat")
	use.prompt.free()
	use.free()


func test_every_piece_of_the_list_is_there() -> void:
	var list := ArenaFurnishing.of(_list_of_the_model())
	var all := list.seats + list.forecourt
	for area: String in list.house:
		all.append_array(list.house[area])
	for row: String in list.trusses:
		all.append_array(list.trusses[row]["teile"])
	var showers := 0
	for g: Dictionary in all:
		var part := str(g["teil"])
		assert_true(InteriorPiece.exists(part), part)
		if part == "dusche_kabine":
			showers += (g["xfs"] as Array).size()
	assert_eq(showers, 2, "one in each dressing room")


## The stages change by the distance to the middle of a block, not to the seat.
func test_seats_around_the_camera_are_never_coarse() -> void:
	var blocks := ArenaSeats.blocks(ArenaFurnishing.of(_list_of_the_model()).seats)
	for part: String in blocks:
		for xfs: Array in blocks[part]:
			if xfs.is_empty():
				continue
			var box := AABB((xfs[0] as Transform3D).origin, Vector3.ZERO)
			for xf: Transform3D in xfs:
				box = box.expand(xf.origin)
			for xf: Transform3D in xfs:
				var off := box.get_center().distance_to(xf.origin)
				assert_true(off + 10.0 < ArenaSeats.NEAR, "%s %.1f m from the middle" % [part, off])


## Walls whose back shows in a room would be missing there.
func test_surfaces_of_the_hall_show_from_both_sides() -> void:
	var folder := "res://assets/materials/surfaces/"
	for file: String in ResourceLoader.list_directory(folder):
		if file.begins_with("arena_"):
			var look: BaseMaterial3D = load(folder + file)
			assert_eq(look.cull_mode, BaseMaterial3D.CULL_DISABLED, file)
