extends "res://tests/test_case.gd"
## News for others in the answer to a request ([ServerPeer.gets]) reach every player, not only
## the one who asked.


func test_a_freed_seat_reaches_the_other_player() -> void:
	var core := ServerCore.new()
	core.map_info = {"name": "Neontal", "pruefsumme": "abc"}
	var hub := ServerHub.new(core)
	var map := ShopMap.new()
	map.venues = NightVenues.new()
	map.venues.add("nachtleben/techno_club", Transform3D.IDENTITY)
	ShopDesk.share(core, map)
	core.clock.seconds = 240.0
	var frame := [1]
	var links := {}
	var news := {}
	for who: String in ["Anna", "Ben"]:
		var id := PlayerName.id_of(who)
		var ends := LocalLink.pair(func() -> int: return frame[0])
		news[id] = 0
		ends[0].message_received.connect(
			func(m: Dictionary) -> void: news[id] += int(m["typ"] == NightMessage.NACHT_STAND)
		)
		hub.add_guest(ends[1])
		links[id] = ends[0]
		ends[0].send_request(GameMessage.hello(1, id, who, ""))
		_run(hub, links, frame)
	var anna := PlayerName.id_of("Anna")
	NightDesk.taken(core)["haus"] = {"3": anna}
	(links[anna] as LocalLink).send_request(NightMessage.use(9, anna, "haus", -1))
	_run(hub, links, frame)
	assert_eq(news.values(), [1, 1], "each player hears of it once")


func _run(hub: ServerHub, links: Dictionary, frame: Array) -> void:
	for k: int in 3:
		frame[0] += 1
		hub.tick(0.1)
		for link: LocalLink in links.values():
			link.poll()
