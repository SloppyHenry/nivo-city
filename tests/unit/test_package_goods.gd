extends "res://tests/test_case.gd"
## Furniture with seat points, pictures of the goods, the pet corner's models, the leash and
## the jackets of the V2 figure.

const FURNITURE := "res://assets/models/innen/wohnungsmoebel/"
const SHOPS := "res://native/rust/src/leben/geschaefte.json"
const VEHICLES := "res://assets/models/fahrzeuge/"
## Models that come without a point: height table of [HomeUseLook].
const NO_POINT: PackedStringArray = ["palettensofa", "palettensessel", "schuhhocker"]


func _piece(teil: String) -> Node3D:
	var node := HomeFurnishing.instantiate_piece(teil)
	node.set_meta("piece", {"teil": teil})
	return node


func test_every_usable_seat_and_bed_has_its_point() -> void:
	if not HomeRules.available():
		return
	var usage := HomeUseDesk.usage()
	var seats := 0
	for teil: String in usage:
		var use := str(usage[teil])
		if teil in NO_POINT:
			continue
		if use != "sitzen" and use != "schlafen":
			continue
		if not ResourceLoader.exists(FURNITURE + teil + ".glb"):
			continue  # the older series has no points: height table of [HomeUseLook]
		var node := _piece(teil)
		var size := HomeUseAim.footprint(teil)
		var at := SeatPoint.of(node, teil, SeatPoint.SEAT if use == "sitzen" else SeatPoint.BED)
		assert_true(at != Vector3.INF, "point of %s" % teil)
		assert_true(at.y > 0.3 and at.y < 0.9, "%s: height %.2f" % [teil, at.y])
		assert_true(
			absf(at.x) < size.x * 0.5 and absf(at.z) < size.y * 0.5, "%s: %s inside" % [teil, at]
		)
		seats += 1
		node.free()
	assert_true(seats >= 25, "%d seats and beds" % seats)


func test_the_middle_place_counts_and_swivel_chairs_use_the_numbered_point() -> void:
	var sofa := _piece("sofa_3sitzer_grau")
	assert_almost_eq(SeatPoint.of(sofa, "sofa_3sitzer_grau", SeatPoint.SEAT).x, 0.0, 0.01)
	sofa.free()
	var chair := _piece("buerostuhl_einfach")
	var at := SeatPoint.of(chair, "buerostuhl_einfach", SeatPoint.SEAT)
	assert_true(at.y > 0.44 and at.y < 0.52, "on the cushion, not at the pivot: %s" % at)
	chair.free()
	var bare := Node3D.new()
	assert_eq(SeatPoint.of(bare, "stuhl_holz", SeatPoint.SEAT), Vector3.INF, "model without one")
	bare.free()


func test_the_cushion_ends_in_front_of_the_seat() -> void:
	for teil: String in ["sessel_blau", "sofa_l_grau", "stuhl_holz", "sofa_3sitzer_grau"]:
		var node := _piece(teil)
		var at := SeatPoint.of(node, teil, SeatPoint.SEAT)
		var edge := SeatPoint.edge(node, teil, at, Vector3.FORWARD)
		assert_true(edge > 0.08 and edge < 0.6, "%s: edge after %.2f m" % [teil, edge])
		node.free()
	var lounger := _piece("liege_schwebe_neon")
	var on := SeatPoint.of(lounger, "liege_schwebe_neon", SeatPoint.SEAT)
	assert_true(is_inf(SeatPoint.edge(lounger, "liege_schwebe_neon", on, Vector3.FORWARD)))
	assert_true(SeatPoint.edge(lounger, "liege_schwebe_neon", on, Vector3.LEFT) < 0.5)
	lounger.free()


func test_goods_garments_and_vehicles_have_pictures() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SHOPS))
	for shop: Dictionary in data["arten"]:
		if str(shop["id"]) in ["friseur", "moebel"]:
			continue
		for ware: Dictionary in shop["sortiment"]:
			assert_true(ItemThumb.image_of(str(ware["id"])) != null, str(ware["id"]))
	for id: String in ["pommes", "currywurst", "paket", "werkzeug", "gutschein", "platte_x"]:
		assert_true(ItemThumb.image_of(id) != null, id)
	for file: String in ResourceLoader.list_directory(VEHICLES):
		if file.ends_with(".glb"):
			assert_true(ItemThumb.image_of(file.get_basename()) != null, file)
	assert_true(ItemThumb.image_of("") == null and ItemThumb.image_of("nichts") == null)


func test_leash_reaches_from_the_hand_to_the_collar() -> void:
	var leash := PetLeash.new()
	assert_eq(leash._links.size(), PetLeash.LINKS)
	var hand := Vector3(0.0, 0.85, 0.0)
	for to: Vector3 in [Vector3(0.9, 0.4, 0.3), Vector3(0.1, 0.3, 0.1), Vector3(0.0, 0.4, 3.0)]:
		leash.span(hand, to, 0.0)
		var from := leash._grip.transform * PetLeash.ROPE_START
		for link: Node3D in leash._links:
			assert_true(link.position.distance_to(from) < 0.001, "links hang together")
			from = link.transform * Vector3(0.0, 0.0, -PetLeash.LINK)
			assert_true(from.y > 0.0, "above the ground")
		assert_true(from.distance_to(to) < 0.01, "ends at the collar: %s" % from)
	leash.free()


func test_pet_corner_models_load_without_far_parts() -> void:
	for root: Node3D in [PetProps.notice(), PetProps.basket()]:
		assert_true(root.find_children("*", "MeshInstance3D", true, false).size() >= 2, root.name)
		assert_eq(root.find_children("*_fern", "", true, false).size(), 0)
		root.free()


func test_bought_jackets_show_on_the_figure_in_their_colour() -> void:
	var cfg := AvatarConfig.new()
	cfg.parts["oberteil"] = "tshirt"
	cfg.colors["oberteil"] = 2
	cfg.colors["jacke"] = 4
	for jacke: String in V2Jackets.BODIES:
		cfg.parts["jacke"] = jacke
		assert_true(V2Mapping.body_glb(cfg).contains(V2Jackets.body_of(jacke)), jacke)
		assert_eq(int(V2Jackets.colors_of(cfg)["oberteil"]), 4, "colour of %s" % jacke)
	assert_eq(int(cfg.colors["oberteil"]), 2, "the top keeps its own colour")
	cfg.parts["jacke"] = "keine"
	assert_eq(int(V2Jackets.colors_of(cfg)["oberteil"]), 2)
