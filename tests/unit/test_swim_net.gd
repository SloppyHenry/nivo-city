extends "res://tests/test_case.gd"
## Swimmers over the real server (ServerCore + ServerHub, LocalLinks): one guest swims and dives
## in the city river, the other sees height and posture; implausible heights are refused, and a
## guest of an older version (no swim fields) still walks and is seen dry.

var _frame: int = 1
var _hub: ServerHub
var _links: Dictionary = {}
var _got: Dictionary = {}


func before_each() -> void:
	WaterQuery.use_city(
		{"rivers": [{"width": 40, "points": [[-500, 0, 10], [500, 0, 9]]}], "lakes": []}, 8.0
	)
	_frame = 1
	var core := ServerCore.new()
	core.map_info = {"name": "Neontal", "pruefsumme": "abc"}
	_hub = ServerHub.new(core)
	_links = {}
	_got = {}


func after_each() -> void:
	WaterQuery.reset()


func _step(delta: float = 0.0) -> void:
	_frame += 1
	_hub.tick(delta)
	for link: LocalLink in _links.values():
		link.poll()


func _join(name: String) -> String:
	var id := PlayerName.id_of(name)
	var ends := LocalLink.pair(func() -> int: return _frame)
	_links[id] = ends[0]
	_got[id] = []
	ends[0].message_received.connect(func(m: Dictionary) -> void: _got[id].append(m))
	_hub.add_guest(ends[1])
	(ends[0] as LocalLink).send_request(GameMessage.hello(1, id, name, ""))
	_step()
	_step()
	return id


func _move(id: String, pos: Vector2, extra: Dictionary = {}) -> void:
	var msg := GameMessage.movement(2, id, pos, 0.0, PlayerModeSwitch.Mode.FUSS)
	msg.merge(extra)
	(_links[id] as LocalLink).send_request(msg)
	_step()
	_step(0.2)
	_step()


func _seen(watcher: String) -> Dictionary:
	var lists: Array = (_got[watcher] as Array).filter(
		func(m: Dictionary) -> bool: return m["typ"] == "mitspieler"
	)
	return (
		lists[-1]["liste"][0] if not lists.is_empty() and not lists[-1]["liste"].is_empty() else {}
	)


func test_welcome_says_the_server_takes_swimmers() -> void:
	var a := _join("Anna")
	var text := JSON.stringify(_got[a])
	assert_true(text.contains('"%s"' % SwimRules.FLAG), "Server meldet Schwimmen")


func test_swimmer_and_diver_are_seen_with_height_and_posture() -> void:
	var a := _join("Anna")
	var b := _join("Ben")
	_move(a, Vector2(0, 0), {"haltung": AvatarSwim.Posture.SWIM, "hoehe": -1.5})
	var s := _seen(b)
	assert_eq(int(s.get("haltung", -9)), AvatarSwim.Posture.SWIM, "schwimmt: %s" % s)
	assert_almost_eq(float(s.get("hoehe", 0.0)), -1.5, 0.01)
	_move(a, Vector2(0.5, 0), {"haltung": AvatarSwim.Posture.DIVE, "hoehe": -2.0})
	s = _seen(b)
	assert_eq(int(s.get("haltung", -9)), AvatarSwim.Posture.DIVE, "taucht: %s" % s)
	assert_almost_eq(float(s.get("hoehe", 0.0)), -2.0, 0.01)


func test_impossible_height_is_refused() -> void:
	var a := _join("Anna")
	var b := _join("Ben")
	_move(a, Vector2(0, 0), {"haltung": AvatarSwim.Posture.SWIM, "hoehe": -1.5})
	_move(a, Vector2(0.5, 0), {"haltung": AvatarSwim.Posture.DIVE, "hoehe": -30.0})
	assert_true(float(_seen(b).get("hoehe", 0.0)) > -5.0, "nicht unter dem Grund")
	_move(a, Vector2(1.0, 60), {"haltung": AvatarSwim.Posture.SWIM, "hoehe": -1.5})
	assert_true(
		int(_seen(b).get("haltung", 0)) != AvatarSwim.Posture.SWIM, "an Land kein Schwimmen"
	)


func test_jump_is_seen_by_the_others_but_not_too_often() -> void:
	var a := _join("Anna")
	var b := _join("Ben")
	assert_true(JSON.stringify(_got[b]).contains('"%s"' % JumpRules.FLAG), "Server meldet Sprünge")
	_move(a, Vector2(3, 40), {JumpRules.FLAG: 7})
	assert_false(_seen(b).has(JumpRules.FLAG), "die erste Zahl ist kein Sprung")
	_step(1.0)
	_move(a, Vector2(3, 40), {JumpRules.FLAG: 8})
	assert_eq(int(_seen(b).get(JumpRules.FLAG, 0)), 1, "Sprung im Stand")
	_move(a, Vector2(3, 40), {JumpRules.FLAG: 9})
	assert_eq(int(_seen(b).get(JumpRules.FLAG, 0)), 1, "zu schnell danach")
	_step(1.0)
	_move(a, Vector2(3, 40), {JumpRules.FLAG: 10})
	assert_eq(int(_seen(b).get(JumpRules.FLAG, 0)), 2, "wieder einer")


func test_figure_of_another_player_jumps_once_per_count() -> void:
	var view := RemotePlayers.new()
	var entry := {"id": "a", "name": "A", "x": 0.0, "z": 0.0, "yaw": 0.0, "modus": 1, "haltung": 0}
	view.show_players([entry.merged({JumpRules.FLAG: 4})])
	var figure := view.figure("a")
	assert_eq(_peak(figure), 0.0, "ein alter Sprung")
	view.show_players([entry.merged({JumpRules.FLAG: 5})])
	assert_true(_peak(figure) > 0.4, "springt")
	assert_eq(figure.body.position.y, 0.0, "und landet")
	view.show_players([entry.merged({JumpRules.FLAG: 5})])
	assert_eq(_peak(figure), 0.0, "nur einmal")
	view.free()


## Highest lift of the body within 1.5 s.
func _peak(figure: RemotePlayer) -> float:
	var out := 0.0
	for i: int in 90:
		figure.advance(1.0e12, 1.0 / 60.0)
		out = maxf(out, figure.body.position.y)
	return out


func test_old_guest_without_swim_fields_walks_and_is_seen_dry() -> void:
	var a := _join("Anna")
	var b := _join("Ben")
	_move(a, Vector2(3, 40))
	var s := _seen(b)
	assert_almost_eq(float(s.get("x", 0.0)), 3.0, 0.01, "alter Stand bewegt sich")
	assert_eq(int(s.get("haltung", 0)), AvatarSwim.Posture.DRY)
