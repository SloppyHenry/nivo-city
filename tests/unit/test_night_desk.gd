extends "res://tests/test_case.gd"
## Seats, dance floors and pool tables in the pubs and clubs through the real server
## ([NightDesk]): one player per stand, close to it, not where a guest is, freed on leaving.

const CLUB := "nachtleben/techno_club"


static func _core() -> ServerCore:
	var core := ServerCore.new()
	core.wall_clock = func() -> int: return 1_800_000_000
	for i: int in 2:
		core.handle(GameMessage.hello(1 + i, ["anna", "ben"][i], ["Anna", "Ben"][i]))
	var map := ShopMap.new()
	map.venues = NightVenues.new()
	map.venues.add(CLUB, Transform3D(Basis(Vector3.UP, 0.7), Vector3(40.0, 0.0, 60.0)))
	ShopDesk.share(core, map)
	core.clock.seconds = 240.0
	return core


static func _venue(core: ServerCore) -> NightVenues.Venue:
	return ShopDesk.shops_of(core).venues.list[0]


## Puts [param who] next to stand [param i].
static func _go(core: ServerCore, who: String, i: int) -> void:
	var p := _venue(core).spot(i)
	core.record(who).position = Vector2(p.x + 0.4, p.z)
	core.record(who).has_position = true


static func _use(core: ServerCore, who: String, i: int, house := "") -> Array[Dictionary]:
	return core.handle(NightMessage.use(9, who, house if house else _venue(core).id, i))


static func _refused(out: Array[Dictionary]) -> bool:
	return out.size() == 1 and str(out[0]["typ"]) == GameMessage.FEHLER


## First stand of [param art] that a guest has ([param busy]) or not.
static func _stand(core: ServerCore, art: String, busy: bool) -> int:
	var v := _venue(core)
	var guests := v.guests(core.clock.seconds, core.clock.hours(), 0.0, PackedInt32Array())
	var there := {}
	for k: int in range(0, guests.size(), 4):
		there[int(guests[k])] = true
	for i: int in v.stands.size():
		if str(v.stands[i]["art"]) == art and there.has(i) == busy:
			return i
	return -1


func test_one_stand_per_player_and_everybody_learns() -> void:
	var core := _core()
	var dance := _stand(core, "tanzflaeche", false)
	assert_true(_refused(_use(core, "anna", dance)), "too far away")
	_go(core, "anna", dance)
	_go(core, "ben", dance)
	var out := _use(core, "anna", dance)
	assert_eq(out.size(), 2, "both players are told")
	assert_eq(out[1]["belegt"], {_venue(core).id: {str(dance): "anna"}})
	assert_eq(GameMessage.decode(GameMessage.encode(out[0])), out[0], "crosses the wire")
	assert_true(_refused(_use(core, "ben", dance)), "taken by anna")
	assert_eq(_use(core, "anna", -1)[0]["belegt"], {}, "anna walks off")
	assert_false(_refused(_use(core, "ben", dance)), "free again")
	assert_eq(HomeUseDesk.stand_up(core, "ben").size(), 2, "leaving the game frees it")
	assert_true(NightDesk.taken(core).is_empty())


func test_no_stand_of_guests_or_staff_and_no_dancing_when_closed() -> void:
	var core := _core()
	for art: String in ["tanzflaeche", "theke"]:
		var i := _stand(core, art, true)
		assert_true(i >= 0, art)
		_go(core, "anna", i)
		assert_true(_refused(_use(core, "anna", i)), art)
	var free := _stand(core, "tanzflaeche", false)
	_go(core, "anna", free)
	core.clock.seconds = 60.0 * 15.0
	assert_true(_refused(_use(core, "anna", free)), "noon")
	assert_true(_refused(_use(core, "anna", 9999)))
	assert_true(_refused(_use(core, "anna", free, "nowhere@1,2")))
	assert_eq(_use(core, "anna", -1, "").size(), 0, "nothing to leave")


func test_players_play_the_clip_of_their_stand() -> void:
	var v := _venue(_core())
	for i: int in v.stands.size():
		var act := v.act(i, 100.0)
		assert_true(NightVenues.clip_name(int(act[0])) in v.stands[i]["clips"], str(i))
	for clip: String in ["trinken", "barhocker_trinken", "dart_werfen"]:
		var parts: Array = NightHands.entry(clip)["teile"]
		assert_true(ResourceLoader.exists(NightHands.DIR + str(parts[0]["teil"]) + ".glb"), clip)


func test_an_order_at_the_counter_is_drunk_at_once_and_everybody_sees_it() -> void:
	var core := ServerCore.new()
	core.wall_clock = func() -> int: return 1_800_000_000
	for i: int in 2:
		core.handle(GameMessage.hello(1 + i, ["anna", "ben"][i], ["Anna", "Ben"][i]))
	var none: Array[GlbPlacement] = []
	var map := ShopMap.of(PartyShip.with_ships(none))
	ShopDesk.share(core, map)
	core.clock.seconds = 150.0
	var site: Dictionary = map.sites[0]
	assert_eq(str(site["art"]), "club")
	var anna := core.record("anna")
	anna.position = Vector2(float(site["x"]), float(site["z"]))
	anna.has_position = true
	var before := JSON.stringify(anna.leben.get("inventar", []))
	var cash := anna.wallet.cash
	var out := core.handle(ShopMessage.buy(9, "anna", str(site["id"]), "bier", 1))
	assert_eq(anna.wallet.cash, cash - 5)
	assert_eq(JSON.stringify(anna.leben.get("inventar", [])), before, "nothing to carry")
	var seen := out.filter(func(m: Dictionary) -> bool: return m["typ"] == NightMessage.NACHT_STAND)
	assert_eq(seen.size(), 2)
	for m: Dictionary in seen:
		assert_eq([m["trinkt"], m["was"]], ["anna", "bier"])


func test_barstool_sit_fit_for_small_medium_and_tall_avatars() -> void:
	var venues := NightVenues.new()
	venues.add("nachtleben/kneipe_ecke", Transform3D(Basis(Vector3.UP, 0.5), Vector3(10, 4, 20)))
	var v := venues.list[0]
	var stool := 0
	assert_eq(str(v.stands[stool]["art"]), "barhocker")
	var seat_h := float(v.stands[stool]["hoehe"])
	assert_true(seat_h > 0.8, "barstool carries seat height")
	var clip := "barhocker_sitzen-loop"
	for h: float in [0.85, 1.0, 1.15]:
		var av := Avatar.new()
		var cfg := AvatarProfile.generate(1)
		cfg.height = h
		av.apply(cfg)
		var ln := NightClips.ensure(av.player, clip)
		av.player.play(ln)
		av.player.seek(av.player.get_animation(ln).length, true)
		av.skeleton.force_update_all_bone_transforms()
		var placed := v.place(stool, av, ln)
		var hips := placed * av.bone_position("Hips")
		var foot: Vector3 = v.stands[stool]["pos"]
		var target := v.current_xf() * Vector3(foot.x, seat_h + SitFit.HIP_LIFT, foot.z)
		assert_true(
			hips.distance_to(target) < 0.08, "height=%.2f hips=%s target=%s" % [h, hips, target]
		)
		av.free()


func test_head_present_in_every_bar_clip() -> void:
	var av := Avatar.new()
	av.apply(AvatarProfile.generate(1))
	for clip: String in ["barhocker_sitzen-loop", "barhocker_trinken", "sitzen-loop", "essen-loop"]:
		var ln := NightClips.ensure(av.player, clip)
		assert_true(ln != &"", "clip loaded: %s" % clip)
		av.player.play(ln)
		av.player.seek(0.5, true)
		av.skeleton.force_update_all_bone_transforms()
		var head := av.bone_position("Head")
		var hips := av.bone_position("Hips")
		assert_true(head.is_finite() and head.y > hips.y, "head above hips in %s" % clip)
		assert_true(av._v2_rig.head_mesh != null and av._v2_rig.head_mesh.visible, clip)
	av.free()


func test_every_chair_in_kneipe_ecke_is_reachable_after_terrain_lift() -> void:
	var p := GlbPlacement.new()
	p.group = "nachtleben"
	p.model = "kneipe_ecke"
	p.transform = Transform3D(Basis.IDENTITY, Vector3(10.0, 0.0, 20.0))
	var venues := NightVenues.of([p])
	p.transform.origin.y = 12.0  # lifted onto a hill after NightVenues.of
	var use := NightUse.new()
	use.venues = venues
	var v := venues.list[0]
	var chairs := 0
	for i: int in v.stands.size():
		if str(v.stands[i]["art"]) in ["sitz", "barhocker"]:
			chairs += 1
			var at := v.spot(i) + Vector3(0.9, 0.0, 0.0)
			assert_true(
				use._in_reach(v, at).has(i), "stand %d (%s) reachable" % [i, v.stands[i]["art"]]
			)
	assert_true(chairs >= 12, "kneipe_ecke has chairs and barstools")
	use.free()


func test_the_bar_card_offers_only_what_is_consumed_there() -> void:
	for kind: Dictionary in ShopRules.catalog():
		if str(kind["id"]) in NightDesk.COUNTERS:
			assert_true((kind["sortiment"] as Array).size() >= 4)
			for w: Dictionary in kind["sortiment"]:
				assert_eq(str(w["art"]), "verzehr")
