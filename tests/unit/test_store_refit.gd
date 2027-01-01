extends "res://tests/test_case.gd"
## Shop rooms that follow the business chosen on the map ([StoreRefit]).

const HOUSE := "stadtbauten/gruenderzeit"


func _house(business: String) -> GlbPlacement:
	var b := GlbPlacement.new()
	b.group = HOUSE.get_slice("/", 0)
	b.model = HOUSE.get_slice("/", 1)
	b.transform = Transform3D.IDENTITY
	b.shop = {"geschaeft": business}
	return b


func test_the_choice_of_the_map_names_the_plan() -> void:
	for business: String in ["spaeti", "kneipe", "plattenladen"]:
		var named := StoreRefit.named(_house(business))
		assert_eq(named, HOUSE if business == "spaeti" else "%s=%s" % [HOUSE, business])
		var plan := StoreRules.plan(named, "")
		assert_true(not plan.is_empty(), business)
		assert_eq((plan["weitere"] as Array).size(), 1, "both rooms")
		for g: Dictionary in StoreRefit.pieces(plan):
			assert_true(InteriorPiece.exists(str(g["teil"])), str(g["teil"]))


## The furniture of the model leaves the shop, everything else of the house stays.
func test_furniture_of_the_model_makes_room() -> void:
	var root := (load("res://assets/models/%s.glb" % HOUSE) as PackedScene).instantiate()
	var groups := HouseList.read(GlbMeta.extras(root))
	root.free()
	var before := _count(groups)
	var left := StoreRefit.emptied(HOUSE, groups)
	assert_true(_count(left) < before, "shop emptied")
	assert_true(_count(left) > before / 2, "flats stay furnished")
	for g: Dictionary in left:
		for xf: Transform3D in g["xfs"]:
			assert_true(not StoreRefit.holds(HOUSE, xf.origin), str(g["teil"]))


## A pub has stools one can sit on, a shop of the same model has not.
func test_seats_come_with_the_business() -> void:
	var pub := _shop_seats("kneipe")
	assert_true(pub >= 8, "%d seats" % pub)
	assert_eq(_shop_seats("plattenladen"), 0)


func _shop_seats(business: String) -> int:
	return (
		HouseSeats
		. stands_of(StoreRefit.named(_house(business)))
		. filter(func(s: Dictionary) -> bool: return StoreRefit.holds(HOUSE, s["polster"]))
		. size()
	)


## The bar serves inside, at its counter.
func test_a_pub_serves_at_its_counter() -> void:
	var list: Array[GlbPlacement] = [_house("kneipe")]
	var bars := ShopMap.of(list).sites.filter(
		func(s: Dictionary) -> bool: return str(s["art"]) == "bar"
	)
	assert_eq(bars.size(), 1)
	if bars.size() == 1:
		var at := Vector3(float(bars[0]["x"]), float(bars[0]["y"]), float(bars[0]["z"]))
		assert_true(StoreRefit.holds(HOUSE, at + Vector3.UP * 0.2), str(at))


func _count(groups: Array[Dictionary]) -> int:
	var n := 0
	for g: Dictionary in groups:
		n += (g["xfs"] as Array).size()
	return n
