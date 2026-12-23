extends "res://tests/test_case.gd"
## Live connection of the map server: switched off by default, answers only on 127.0.0.1 with
## the token, takes changes as one undo step and refuses broken or outdated ones.

const FILE := "user://map_live_test.json"

var _map: MapData
var _history: BuildHistory
var _why := ""


func _live() -> MapLive:
	_map = MapTemplates.create(&"leer", 1, 1, "Probe")
	_history = BuildHistory.new()
	_why = ""
	var desk := MapLiveDesk.new()
	desk.map = _map
	desk.blocked = func() -> String: return _why
	desk.replace = func(label: String, state: Dictionary) -> void:
		_history.record(label, MapState.capture(_map), state)
		MapState.restore(_map, state)
	var live := MapLive.new()
	live.file = FILE
	live.desk = desk
	return live


func _file() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(FILE))


## Sends [param text] like the map server and returns the answer line ("" = closed).
func _send(live: MapLive, text: String) -> String:
	var peer := StreamPeerTCP.new()
	assert_eq(peer.connect_to_host("127.0.0.1", int(_file()["port"])), OK)
	var sent := false
	var got := PackedByteArray()
	for i: int in 200:
		live._process(0.001)
		peer.poll()
		if peer.get_status() == StreamPeerTCP.STATUS_CONNECTED:
			if not sent:
				peer.put_data(text.to_utf8_buffer())
				sent = true
			if peer.get_available_bytes() > 0:
				got.append_array(peer.get_data(peer.get_available_bytes())[1])
		elif sent:
			break
		OS.delay_msec(2)
	return got.get_string_from_utf8()


func _ask(live: MapLive, rq: Dictionary) -> Dictionary:
	rq["token"] = _file()["token"]
	var v: Variant = JSON.parse_string(_send(live, JSON.stringify(rq) + "\n"))
	return v if v is Dictionary else {}


func _street() -> Dictionary:
	return {
		"knoten":
		[{"id": 0, "x": 0.0, "z": 0.0, "y": 0.0}, {"id": 1, "x": 90.0, "z": 0.0, "y": 0.0}],
		"segmente":
		[{"id": 0, "a": 0, "b": 1, "class": "GRID", "kind": "strasse", "name": "", "points": []}],
	}


func test_off_by_default() -> void:
	assert_false(MapLive.wanted)
	assert_false(FileAccess.file_exists(MapLive.FILE), "keine Zugangsdatei")


func test_silent_without_the_token() -> void:
	var live := _live()
	assert_true(live.start())
	assert_eq(_send(live, '{"op":"get"}\n'), "")
	assert_eq(_send(live, '{"op":"get","token":"falsch"}\n'), "")
	assert_eq(_send(live, "GET / HTTP/1.1\r\n\r\n"), "")
	live.stop()
	assert_false(FileAccess.file_exists(FILE), "Zugangsdatei nach dem Ausschalten weg")
	live.free()


func test_change_is_one_undo_step() -> void:
	var live := _live()
	assert_true(live.start())
	var doc := _ask(live, {"op": "get"})
	assert_eq(str(doc["doc"]["name"]), "Probe")
	var rq := {"op": "apply", "revision": doc["revision"], "changes": _street()}
	var done := _ask(live, rq)
	assert_true(bool(done.get("ok", false)), str(done))
	assert_eq(_map.segments.size(), 1)
	assert_true(done["revision"] != doc["revision"])
	assert_eq(_ask(live, rq)["error"], "changed", "veralteter Stand")
	MapState.restore(_map, _history.undo())
	assert_eq(_map.segments.size(), 0)
	assert_false(_history.can_undo(), "genau ein Schritt")
	live.stop()
	live.free()


func test_refuses_broken_changes() -> void:
	var live := _live()
	assert_true(live.start())
	var rev: Variant = _ask(live, {"op": "info"})["revision"]
	for bad: Dictionary in [{"segmente": "x"}, {"name": "Neu"}, {"knoten": [{"id": "a"}]}]:
		var a := _ask(live, {"op": "apply", "revision": rev, "changes": bad})
		assert_false(bool(a.get("ok", true)), str(bad))
	_why = "busy"
	assert_eq(_ask(live, {"op": "apply", "revision": rev, "changes": _street()})["error"], "busy")
	assert_eq(_map.segments.size(), 0)
	assert_false(_history.can_undo())
	live.stop()
	live.free()


func _town() -> Dictionary:
	var out := _street()
	(out["knoten"] as Array).append({"id": 2, "x": 0.0, "z": 90.0, "y": 0.0})
	out["plaetze"] = [
		{
			"name": "Rund",
			"kind": "bw",
			"x": 120.0,
			"z": 0.0,
			"radius": 16.0,
			"rx": 16.0,
			"ry": 16.0,
			"angle_deg": 0.0
		}
	]
	return out


func _apply(live: MapLive, changes: Dictionary, extra: Dictionary = {}) -> Dictionary:
	var rq := {"op": "apply", "revision": live.desk.revision(), "changes": changes}
	return live.desk.handle(rq.merged(extra))


func test_pause_and_stop_hold_changes_back() -> void:
	var live := _live()
	live.desk.log.set_paused(true)
	assert_eq(_apply(live, _street())["error"], "paused")
	assert_true(bool(live.desk.handle({"op": "info"})["ok"]), "ansehen geht weiter")
	live.desk.log.stop()
	assert_eq(_apply(live, _street())["error"], "stopped")
	assert_eq(live.desk.handle({"op": "undo"})["error"], "stopped")
	assert_eq(_map.segments.size(), 0)
	live.desk.log.set_paused(false)
	assert_true(bool(_apply(live, _street())["ok"]))
	live.free()


func test_take_back_returns_to_the_start_and_stops() -> void:
	var live := _live()
	assert_true(bool(_apply(live, _town(), {"tool": "street_add"})["ok"]))
	assert_true(bool(_apply(live, {"haltepunkte": []}, {"tool": "stop_add"})["ok"]))
	assert_eq(_map.plazas.size(), 1)
	assert_eq(live.desk.log.steps, 2)
	assert_false(live.desk.log.has_own_edits(live.desk.revision()))
	live.desk.take_back()
	assert_eq([_map.segments.size(), _map.plazas.size()], [0, 0])
	assert_eq(live.desk.log.gate(), "stopped")
	assert_eq(live.desk.log.steps, 0)
	MapState.restore(_map, _history.undo())
	assert_eq(_map.plazas.size(), 1, "Rückgängig holt alles wieder")
	live.free()


func test_own_edits_are_noticed() -> void:
	var live := _live()
	assert_true(bool(_apply(live, _street())["ok"]))
	_map.stops.append({"art": "bus", "x": 1.0, "z": 1.0, "rot": 0.0})
	assert_true(live.desk.log.has_own_edits(live.desk.revision()))
	live.free()


func test_log_says_what_happened() -> void:
	var live := _live()
	var got: Array = []
	live.desk.applied.connect(func(d: Dictionary, at: Vector2) -> void: got.append([d, at]))
	var extra := {"tool": "street_add", "client": "Klient\n", "at": [45, 0]}
	assert_true(bool(_apply(live, _street(), extra)["ok"]))
	var e: Dictionary = live.desk.log.entries[-1]
	assert_eq(MapLivePanel.line(e), "Straße bauen: +1 Straße")
	assert_eq(live.desk.log.client, "Klient")
	assert_eq(got[0][1], Vector2(45, 0))
	assert_eq((got[0][0]["spots"] as Array).size(), 2)
	assert_true(live.desk.log.connected(Time.get_ticks_msec()))
	assert_false(live.desk.log.connected(Time.get_ticks_msec() + MapLiveLog.ALIVE_MS))
	assert_eq(live.desk._place([1.0e30, 0]).x, _map.bounds.end.x, "Ort bleibt auf der Karte")
	assert_eq(live.desk._place("x"), Vector2.INF)
	live.free()
