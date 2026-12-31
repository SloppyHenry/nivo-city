extends "res://tests/test_case.gd"
## Sign, window and room of a shop belong to the same business ([ShopPictures]).


func test_every_business_of_a_place_has_a_picture_of_its_room() -> void:
	for model: String in StoreRules.rooms():
		if not StoreRefit.follows(model):
			continue
		for business: String in ShopPictures.choices(model):
			var named := "%s=%s" % [model, business]
			var one := ShopPictures._entry(named)
			assert_eq(int(one.get("count", 0)), StoreRefit.areas(model).size(), named)
			var plan := ShopPictures.fingerprint(named)
			assert_eq(one.get("plan", ""), plan, named + ": run laden_bild.gd again")


func test_the_window_changes_with_the_sign() -> void:
	var p := GlbPlacement.new()
	p.group = "stadtbauten"
	p.model = "gruenderzeit"
	p.transform = Transform3D(Basis.IDENTITY, Vector3(40.0, 0.0, -12.5))
	var seen: Array[int] = []
	for business: String in ShopPictures.choices("stadtbauten/gruenderzeit"):
		p.shop = {"geschaeft": business}
		var sign_of := HouseKind.shop("stadtbauten/gruenderzeit", p.transform, p.shop)
		assert_eq(sign_of["geschaeft"], business, "the sign")
		var room := ShopPictures.with_business(StoreRefit.named(p))
		assert_eq(room, "stadtbauten/gruenderzeit=" + business, "the room")
		var one := ShopPictures.of(p)
		assert_eq(one, ShopPictures._entry("stadtbauten/gruenderzeit=" + business), "the window")
		assert_false(seen.has(int(one["first"])), "a picture of its own")
		seen.append(int(one["first"]))
	assert_eq(seen.size(), 6)
