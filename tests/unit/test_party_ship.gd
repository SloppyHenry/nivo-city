extends "res://tests/test_case.gd"
## The party ship at its pier: one can walk from the bank over the gangway to the upper deck,
## the railings hold, swimmers stay outside, and the server knows its bar and its seats.


static func _solids() -> SolidWorld:
	var out := SolidWorld.create()
	PartyShip.raise(out, func(_x: float, _z: float) -> float: return 0.0)
	return out


## Walks through [param way] (points in the space of [param xf]); the feet at the end.
static func _walk(solids: SolidWorld, xf: Transform3D, way: Array[Vector2], y: float) -> Vector3:
	var p := xf * Vector3(way[0].x, 0.0, way[0].y)
	p.y = y
	for i: int in range(1, way.size()):
		var goal := xf * Vector3(way[i].x, 0.0, way[i].y)
		for k: int in 400:
			var step := Vector2(goal.x - p.x, goal.z - p.z).limit_length(0.05)
			if step.length() < 0.01:
				break
			var at := solids.walk(
				Vector2(p.x, p.z), Vector2(p.x, p.z) + step, p.y, PackedVector3Array()
			)
			var h := WalkDecks.height_at(at.x, at.y, p.y)
			p = Vector3(at.x, 0.0 if is_nan(h) else h, at.y)
	return p


func test_from_the_bank_to_the_upper_deck_and_back() -> void:
	var piers := PartyShip.piers()
	assert_eq(piers.size(), 1, "the map has a ship")
	var solids := _solids()
	var pier := piers[0]
	var ship := PartyShip.ship_at(pier)
	var gate := ship * Vector3(3.0, 0.0, 1.75)
	var gate_x := (pier.affine_inverse() * gate).x
	var on_board := _walk(
		solids,
		pier,
		(
			[Vector2(0, 5), Vector2(0, -12), Vector2(gate_x, -13), Vector2(gate_x, -15)]
			as Array[Vector2]
		),
		0.0
	)
	assert_almost_eq(on_board.y, ship.origin.y + PartyShip.MAIN_Y, 0.02, "on the main deck")
	var local := ship.affine_inverse() * on_board
	var up := _walk(
		solids,
		ship,
		(
			[
				Vector2(local.x, local.z),
				Vector2(0.0, 1.75),
				Vector2(0.0, 6.5),
				Vector2(-1.5, 13.6),
				Vector2(-2.65, 13.6),
				Vector2(-2.65, 7.8),
				Vector2(-1.5, 7.0)
			]
			as Array[Vector2]
		),
		on_board.y
	)
	assert_almost_eq(up.y, ship.origin.y + PartyShip.UPPER_Y, 0.02, "on the upper deck")
	var out := ship * Vector3(9.0, 0.0, 7.0)
	var rail := solids.walk(Vector2(up.x, up.z), Vector2(out.x, out.z), up.y, [])
	assert_true(absf((ship.affine_inverse() * Vector3(rail.x, 0, rail.y)).x) < 3.7, "railing")


func test_swimmers_stay_outside_and_never_reach_a_deck() -> void:
	var solids := _solids()
	var ship := PartyShip.ship_at(PartyShip.piers()[0])
	var a := ship * Vector3(-8.0, 0.0, 0.0)
	var b := ship * Vector3(8.0, 0.0, 0.0)
	var y := ship.origin.y + 1.0 - AvatarSwim.FLOAT
	var end := solids.walk(Vector2(a.x, a.z), Vector2(b.x, b.z), y, PackedVector3Array())
	assert_true((ship.affine_inverse() * Vector3(end.x, 0, end.y)).x < -3.4, "hull")
	assert_true(is_nan(WalkDecks.height_at(ship.origin.x, ship.origin.z, y)), "no deck from below")


func test_the_server_knows_bar_and_deck_height() -> void:
	_solids()
	var none: Array[GlbPlacement] = []
	var map := ShopMap.of(PartyShip.with_ships(none))
	var ships := map.venues.list.filter(
		func(n: NightVenues.Venue) -> bool: return n.model == PartyShip.MODEL
	)
	assert_eq(ships.size(), 1)
	assert_eq(map.sites.size(), 2, "a counter on each deck")
	var ship := PartyShip.ship_at(PartyShip.piers()[0])
	for s: Dictionary in map.sites:
		var h := WalkDecks.height_at(float(s["x"]), float(s["z"]), float(s["y"]))
		assert_almost_eq(h, float(s["y"]), 0.1, "customers stand on the deck")
	var v: NightVenues.Venue = ships[0]
	for i: int in v.stands.size():
		var p := v.spot(i)
		var deck := WalkDecks.height_at(p.x, p.z, p.y + 0.2)
		# The helmsman stands in the raised wheelhouse.
		if v.model == PartyShip.MODEL and str(v.stands[i]["art"]) == "raucher":
			continue  # leans over the rail
		assert_true(p.y - deck < 0.8, "stand %d on a deck" % i)
	var at := Vector2(ship.origin.x, ship.origin.z)
	assert_true(SwimRules.on_deck(ship.origin.y + PartyShip.UPPER_Y, at))
	assert_false(SwimRules.on_deck(3.0, at), "no height made up")
	assert_false(SwimRules.on_deck(0.0, Vector2.ZERO))


func test_music_of_the_nearest_open_house() -> void:
	var none: Array[GlbPlacement] = []
	var venues := NightVenues.of(PartyShip.with_ships(none))
	venues.add("nachtleben/techno_club", Transform3D(Basis.IDENTITY, Vector3(-100, 0, -500)))
	var ear := Vector3(-102.0, 1.7, -500.0)
	assert_eq(NightMusic.heard(venues, ear, 23.5).model, "nachtleben/techno_club")
	assert_eq(NightMusic.heard(venues, ear, 14.0).model, "nachtleben/techno_club", "never closes")
	assert_eq(NightMusic.heard(venues, Vector3(300, 0, 0), 23.5), null, "too far")
