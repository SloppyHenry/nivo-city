extends "res://tests/test_case.gd"
## The concert arena: its place on the map, sections by distance, LED walls and the audience.
## The hall here is a stand-in made of boxes with the node names of the model.

const SIZE := Vector3(100.0, 30.0, 120.0)

static var _reader: GDScript = load("res://tools/dev/building_meta_run.gd")


static func _mesh(root: Node3D, label: String) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.name = label
	var box := BoxMesh.new()
	box.size = SIZE
	mesh.mesh = box
	root.add_child(mesh)
	return mesh


static func _model() -> Node3D:
	var root := Node3D.new()
	for part: String in ["huelle", "huelle_fern", "bogen", "bogen_fern", "vorplatz", "foyer"]:
		_mesh(root, "arena_" + part)
	for part: String in ["foyer_glas", "umgang", "rang", "vip", "saal", "backstage"]:
		_mesh(root, "arena_" + part)
	var list := []
	for wall: String in ["led_aussen_front", "led_platz_links_cover", "led_buehne"]:
		_mesh(root, wall)
		var kind := "cover" if wall.ends_with("cover") else "led"
		list.append({"knoten": wall, "motiv": kind + "_neonkutter"})
	var seats := [{"art": "sitz", "e": 0, "x": -18.5, "y": 4.0, "z": 1.2, "grad": 270.0}]
	seats.append({"art": "liege", "e": 0, "x": 0.0, "y": 0.0, "z": 0.0, "grad": 0.0})
	seats.append({"art": "sitz", "e": 0, "x": 5.0, "y": 52.0, "z": 0.45, "grad": 0.0})
	var lamp := {"x": 1.0, "y": 56.0, "z": 9.0, "farbe": "ffd9a0", "reichweite_m": 16.0}
	lamp["abschnitt"] = "foyer"
	root.set_meta(&"licht_json", JSON.stringify([lamp]))
	root.set_meta(&"led_json", JSON.stringify(list))
	root.set_meta(&"plaetze_json", JSON.stringify(seats))
	return root


static func _hall(xf := Transform3D.IDENTITY) -> ArenaHall:
	var hall := ArenaHall.new()
	hall.transform = xf
	hall.build(_model())
	return hall


static func _seen(hall: ArenaHall, section: String) -> bool:
	return (hall.sections[section][0] as MeshInstance3D).visible


func test_a_map_prop_places_the_arena() -> void:
	var props := [{"typ": "ampel", "x": 1.0, "z": 2.0, "rot": 0.0}]
	props.append({"typ": Arena.PROP, "x": 100.0, "z": -50.0, "rot": 90.0})
	var list := Arena.spots_in(props, func(_x: float, _z: float) -> float: return 3.5)
	assert_eq(list.size(), 1)
	assert_true(list[0].origin.is_equal_approx(Vector3(100.0, 3.55, -50.0)))
	# Turned by 90 degrees the forecourt (-z) lies towards -x.
	assert_true((list[0] * Vector3(0.0, 0.0, -80.0)).is_equal_approx(Vector3(20.0, 3.55, -50.0)))


func test_the_floor_lies_above_the_highest_ground_of_the_lot() -> void:
	var props := [{"typ": Arena.PROP, "x": 0.0, "z": 0.0, "rot": 90.0}]
	var slope := func(x: float, _z: float) -> float: return x * 0.01
	# Turned by 90 degrees the lot reaches from x -92 to 78.
	assert_almost_eq(Arena.spots_in(props, slope)[0].origin.y, 0.78 + Arena.LIFT, 0.001)


func test_cars_and_pedestrians_stay_outside() -> void:
	var solids := SolidWorld.create()
	solids.add_outline(Arena.outline(Transform3D(Basis(), Vector3(200.0, 0.0, 0.0))))
	var from := Vector2(200.0, -75.0)
	var at := solids.walk(from, from + Vector2(0.0, 9.5), 0.0, PackedVector3Array())
	assert_true(at.y < -66.0, "stopped at the glass front, at z %.1f" % at.y)


func test_the_player_walks_on_the_floors_of_the_lot_only() -> void:
	var hall := _hall()
	hall.transform = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(300.0, 2.0, 10.0))
	assert_true(hall.holds(hall.transform * (Vector3(0.0, 0.0, -80.0))), "forecourt")
	assert_true(hall.holds(hall.transform * (Vector3(30.0, 12.0, 0.0))), "boxes")
	assert_false(hall.holds(hall.transform * (Vector3(0.0, 0.0, -95.0))), "street")
	assert_true(hall.is_inside(hall.transform * (Vector3(0.0, 0.0, -60.0))), "foyer")
	assert_false(hall.is_inside(hall.transform * (Vector3(0.0, 0.0, -80.0))), "forecourt")
	var halls: Array[ArenaHall] = [hall]
	assert_eq(ArenaHall.at(halls, hall.position), hall)
	assert_true(ArenaHall.at(halls, Vector3.ZERO) == null)
	hall.free()


func test_sections_follow_the_camera() -> void:
	var hall := _hall()
	hall.show_for(Vector3(0.0, 2.0, -500.0))
	assert_true(_seen(hall, "huelle_fern") and not _seen(hall, "huelle"), "far away")
	assert_false(_seen(hall, "foyer") or _seen(hall, "rang") or _seen(hall, "led_innen"))
	hall.show_for(Vector3(0.0, 2.0, -90.0))
	assert_true(_seen(hall, "huelle") and not _seen(hall, "huelle_fern"), "forecourt")
	assert_true(_seen(hall, "foyer") and _seen(hall, "umgang") and _seen(hall, "led_platz"))
	assert_false(_seen(hall, "saal"), "the hall itself is hidden behind walls")
	hall.show_for(Vector3(0.0, 2.0, 0.0))
	for part: String in ["huelle", "foyer", "umgang", "saal", "rang", "vip", "led_innen"]:
		assert_true(_seen(hall, part), part)
	hall.free()


## At the limit nothing flips back and forth.
func test_far_stage_has_slack() -> void:
	var hall := _hall()
	var flips := 0
	var last := false
	for k: int in 100:
		var gap := ArenaHall.FAR_M + (3.0 if k % 2 == 0 else -3.0)
		hall.show_for(Vector3(0.0, 2.0, ArenaHall.HULL.position.y - gap))
		flips += int(k > 0 and _seen(hall, "huelle") != last)
		last = _seen(hall, "huelle")
	assert_eq(flips, 0)
	hall.free()


func test_seats_come_from_the_list() -> void:
	var hall := _hall()
	assert_eq(hall.seats.size(), 1, "seats of the stands only")
	assert_true(hall.seats[0].is_equal_approx(Vector4(-18.5, 0.75, -4.0, 270.0)))
	var lamp := hall.sections["foyer"][-1] as OmniLight3D
	assert_eq(lamp.position, Vector3(1.0, 9.0, -56.0), "light of the list")
	hall.free()


func test_every_band_has_all_its_pictures() -> void:
	var bands: PackedStringArray = ClassDB.class_call_static(ArenaShow.NATIVE, &"bands")
	assert_eq(bands.size(), 8)
	for band: String in bands:
		for kind: String in ["led", "cover", "plakat"]:
			for path: String in BandWall.files(kind, band).values():
				assert_true(ResourceLoader.exists(path), path)


func test_walls_show_the_bands_of_the_programme() -> void:
	var hall := _hall()
	var show := ArenaShow.of(hall)
	show.hours = func() -> float: return 44.5
	show.refresh()
	assert_eq(str(show.moment["phase"]), "vorband")
	assert_true(show.moment["buehne"] != show.moment["aussen"], "support act")
	for wall: BandWall in hall.walls:
		var inside := wall.node.name == &"led_buehne"
		assert_eq(wall.band, str(show.moment["buehne" if inside else "aussen"]))
		assert_eq(wall.kind, "cover" if String(wall.node.name).ends_with("cover") else "led")
	for k: int in 400:
		for wall: BandWall in hall.walls:
			wall.advance(0.1)
		if hall.walls.all(func(w: BandWall) -> bool: return w._shown >= 1.0):
			break
		OS.delay_msec(20)
	assert_true(hall.walls.all(func(w: BandWall) -> bool: return w._shown >= 1.0), "faded in")
	show.free()
	hall.free()


## Same clock, same audience on two computers; never more people than allowed.
func test_audience_is_the_same_for_everybody() -> void:
	var seats := PackedVector4Array()
	for i: int in 3500:
		seats.append(Vector4(19.0 + float(i / 60) * 0.8, 1.2, float(i % 60) * 0.5 - 15.0, 90.0))
	var colors := ArenaAudience.colors()
	assert_eq(colors.size(), 48)
	var lists := []
	for k: int in 2:
		var rules := (
			ClassDB.class_call_static(ArenaShow.NATIVE, &"create", 77, seats, colors) as RefCounted
		)
		assert_true(rules.call(&"tick", 46.0, 9000.0, Vector3(5.0, 1.7, 0.0), 1500, 18))
		var far: PackedFloat32Array = rules.call(&"far")
		assert_eq(far.size() / 20 + (rules.call(&"figures") as Array).size(), 1500)
		assert_false(rules.call(&"tick", 46.0, 9000.4, Vector3(5.0, 1.7, 0.0), 1500, 18))
		lists.append(far)
	assert_eq(lists[0], lists[1])


func test_figure_of_the_audience_is_cheap() -> void:
	var mesh := AudienceFigure.mesh()
	assert_true(mesh.get_faces().size() / 3 <= 72)
	assert_almost_eq(mesh.get_aabb().size.y, 1.67, 0.1)


## The shader takes this many colors for hair and faces.
func test_colors_of_the_figures_fill_the_shader() -> void:
	for part: StringName in [&"hair", &"face"]:
		var colors: PackedColorArray = AudienceFigure.material().get_shader_parameter(part)
		assert_eq(colors.size(), AudienceFigure.LOOKS)


func test_hall_light_goes_down_for_the_bands() -> void:
	var light := ArenaLight.new()
	light.follow(0.1, true)
	var up := light.hall[0].light_energy
	light.follow(1.0)
	assert_almost_eq(light.hall[0].light_energy, up, 0.001, "nothing jumps")
	light._process(ArenaLight.FADE_S * 0.1)
	assert_true(light.hall[0].light_energy < up)
	light._process(ArenaLight.FADE_S)
	assert_almost_eq(light.hall[0].light_energy, up * ArenaLight.SHOW_LEVEL, 0.001)
	assert_almost_eq(light.foyer[0].light_energy, ArenaLight.FOYER_ENERGY, 0.001)
	light.guided = true
	light.level = 0.7
	light.follow(0.1)
	assert_almost_eq(light.level, 0.7, 0.001, "the light show leads")
	light.free()


func test_no_grass_grows_on_the_lot() -> void:
	var ground := CityGround.new()
	ground.rings = [
		PackedVector2Array([Vector2(0, 0), Vector2(99, 0), Vector2(99, 99), Vector2(0, 99)])
	]
	ground.bases = PackedByteArray([CityGround.Kind.LAWN])
	var lot := PackedVector2Array(
		[Vector2(20, 20), Vector2(60, 20), Vector2(60, 60), Vector2(20, 60)]
	)
	var lots: Array[PackedVector2Array] = [lot]
	assert_true(int(ground.field([]).call(&"grass_at", Vector2(40, 40))) > 0, "lawn")
	assert_eq(int(ground.field([], [], lots).call(&"grass_at", Vector2(40, 40))), 0, "lot")


func test_trucks_stand_at_the_ramps() -> void:
	var truck := {"modell": "trailer_semi_box", "x": -9.0, "y": -64.0, "z": 0.0, "grad": 180.0}
	var yard := ArenaYard.create([truck, {"modell": "gibt_es_nicht"}])
	assert_eq(yard.get_child_count(), 1)
	assert_eq((yard.get_child(0) as Node3D).position, Vector3(-9.0, 0.0, 64.0))
	var shape := yard.find_children("*", "CollisionShape3D", true, false)[-1] as CollisionShape3D
	assert_true((shape.shape as BoxShape3D).size.z > 6.0, "as long as a trailer")
	yard.free()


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
	var sorted := _count(list.seats) + _count(list.forecourt) + _count(list.house) + hung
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


func test_every_piece_of_the_list_is_there() -> void:
	var list := ArenaFurnishing.of(_list_of_the_model())
	var all := list.seats + list.forecourt + list.house
	for row: String in list.trusses:
		all.append_array(list.trusses[row]["teile"])
	var showers := 0
	for g: Dictionary in all:
		var part := str(g["teil"])
		assert_true(InteriorPiece.exists(part), part)
		if part == "dusche_kabine":
			showers += (g["xfs"] as Array).size()
	assert_eq(showers, 2, "one in each dressing room")
