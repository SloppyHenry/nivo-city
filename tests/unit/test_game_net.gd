extends "res://tests/test_case.gd"
## Nachrichten und LocalLink: Zustellung erst im nächsten Frame, Reihenfolge, JSON, Müll.

var _frame: int = 0
var _got: Array[Dictionary] = []


func before_each() -> void:
	_frame = 10
	_got = []


func _pair() -> Array[LocalLink]:
	var links := LocalLink.pair(func() -> int: return _frame)
	links[1].message_received.connect(func(m: Dictionary) -> void: _got.append(m))
	return links


func _all_types() -> Array[Dictionary]:
	var money := {"bar": 210, "konto": 0}
	var snap := {"geld": money, "uhr": {"sekunden": 12.5}, "profil": {"name": "Gäst ß"}}
	return [
		GameMessage.hello(1, "lokal"),
		GameMessage.welcome(1, "lokal", snap),
		GameMessage.state("lokal", snap),
		GameMessage.movement(2, "lokal", Vector2(12.25, -40.5), 1.5, 2),
		GameMessage.test_booking(3, "lokal"),
		GameMessage.money_changed("lokal", money, 10, "test"),
		GameMessage.error("unbekannt", "Wer?", GameMessage.hello(4, "x")),
		GameMessage.error("kaputt", "Ohne Anfrage"),
		GameMessage.query(5, "anna"),
		GameMessage.query_reply(GameMessage.query(5, "anna"), {"name": "Neontal"}, 1, ""),
		GameMessage.ping(6, "anna"),
		GameMessage.pong(GameMessage.ping(6, "anna")),
		GameMessage.players("anna", [{"id": "ben", "x": 1.5}]),
		GameMessage.traffic("anna", "AQAAAAA="),
		GameMessage.avatar_change(7, "anna", AvatarProfile.generate(3).to_dict()),
		GameMessage.profile("anna", "ben", "Ben", {"seed": 5}),
		MapMessage.request(7, "anna", 0),
		MapMessage.part(MapMessage.request(7, "anna", 0), 3, 100, "ab", "QUJD"),
	]


## Vergleich nach Wert: JSON kennt nur eine Zahlenart.
func _same(a: Variant, b: Variant) -> bool:
	if (a is int or a is float) and (b is int or b is float):
		return float(a) == float(b)
	if a is Dictionary and b is Dictionary:
		var x: Dictionary = a
		var y: Dictionary = b
		return (
			x.size() == y.size()
			and x.keys().all(func(k: Variant) -> bool: return y.has(k) and _same(x[k], y[k]))
		)
	if a is Array and b is Array:
		var u: Array = a
		var v: Array = b
		return (
			u.size() == v.size()
			and range(u.size()).all(func(i: int) -> bool: return _same(u[i], v[i]))
		)
	return typeof(a) == typeof(b) and a == b


func test_every_type_survives_json() -> void:
	var seen: Dictionary[String, bool] = {}
	for msg: Dictionary in _all_types():
		assert_eq(GameMessage.problem(msg), "", str(msg))
		var raw: Variant = JSON.parse_string(JSON.stringify(msg))
		assert_true(_same(msg, raw), "JSON: %s -> %s" % [msg, raw])
		assert_true(_same(msg, GameMessage.decode(GameMessage.encode(msg))), str(msg))
		seen[str(msg["typ"])] = true
	assert_eq(seen.size(), GameMessage.FIELDS.size(), "jede Art geprüft")


func test_decode_restores_field_types() -> void:
	var msg := GameMessage.movement(7, "lokal", Vector2(3.0, 4.0), 0.0, 1)
	var back := GameMessage.decode(GameMessage.encode(msg))
	assert_eq(typeof(back["anfrage_id"]), TYPE_INT)
	assert_eq(typeof(back["modus"]), TYPE_INT)
	assert_eq(typeof(back["x"]), TYPE_FLOAT)


func test_delivery_only_in_next_frame() -> void:
	var links := _pair()
	assert_true(links[0].send_request(GameMessage.hello(1, "lokal")))
	assert_eq(_got.size(), 0, "nicht sofort")
	links[1].poll()
	assert_eq(_got.size(), 0, "nicht im selben Frame")
	_frame += 1
	assert_eq(_got.size(), 0, "ohne poll nichts")
	links[1].poll()
	assert_eq(_got.size(), 1, "nächster Frame")
	links[1].poll()
	assert_eq(_got.size(), 1, "nur einmal")


func test_order_is_kept() -> void:
	var links := _pair()
	for i: int in 5:
		links[0].send_request(GameMessage.hello(i, "lokal"))
	_frame += 1
	links[0].send_request(GameMessage.hello(5, "lokal"))
	links[1].poll()
	assert_eq(_got.size(), 5, "die neue wartet")
	_frame += 1
	links[1].poll()
	for i: int in 6:
		assert_eq(int(_got[i]["anfrage_id"]), i)


func test_reply_during_poll_waits_a_frame() -> void:
	var links := _pair()
	var replies: Array[Dictionary] = []
	links[0].message_received.connect(func(m: Dictionary) -> void: replies.append(m))
	links[1].message_received.connect(
		func(_m: Dictionary) -> void: links[1].send_request(GameMessage.welcome(1, "lokal", {}))
	)
	links[0].send_request(GameMessage.hello(1, "lokal"))
	_frame += 1
	links[1].poll()
	links[0].poll()
	assert_eq(replies.size(), 0, "Antwort nicht im selben Frame")
	_frame += 1
	links[0].poll()
	assert_eq(replies.size(), 1)


func test_messages_are_copies() -> void:
	var links := _pair()
	var snap := {"geld": {"bar": 1}}
	links[0].send_request(GameMessage.state("lokal", snap))
	snap["geld"]["bar"] = 999
	_frame += 1
	links[1].poll()
	assert_eq(int(_got[0]["zustand"]["geld"]["bar"]), 1)


func test_broken_messages_are_dropped() -> void:
	var links := _pair()
	var good := GameMessage.movement(1, "lokal", Vector2.ZERO, 0.0, 1)
	var bad: Array[Dictionary] = [
		{},
		{"anfrage_id": 1},
		{"typ": "gibtsnicht"},
		{"typ": 5},
		{"typ": GameMessage.HALLO, "spieler_id": "lokal"},
		{"typ": GameMessage.HALLO, "anfrage_id": "1", "spieler_id": "lokal"},
		{"typ": GameMessage.HALLO, "anfrage_id": 1.5, "spieler_id": "lokal"},
		{"typ": GameMessage.HALLO, "anfrage_id": 1, "spieler_id": 7},
		{"typ": GameMessage.HALLO, "anfrage_id": 1, "spieler_id": "lokal", "extra": 1},
		GameMessage.state("lokal", {"pos": Vector2.ONE}),
		GameMessage.state("lokal", {"n": INF}),
		GameMessage.state("lokal", {1: 2}),
		good.merged({"x": NAN}, true),
		good.merged({"x": "0"}, true),
	]
	for msg: Dictionary in bad:
		assert_false(links[0].send_request(msg), str(msg))
	assert_eq(links[0].dropped, bad.size())
	_frame += 1
	links[1].poll()
	assert_eq(_got.size(), 0)


func test_broken_text_is_ignored() -> void:
	for text: String in ["", "{", "[]", "null", "5", '{"typ":"hallo"}', '{"x":1}']:
		assert_true(GameMessage.decode(text).is_empty(), text)
