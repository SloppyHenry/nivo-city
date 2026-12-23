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
	for art: String in ["tanzflaeche", "dj"]:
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
