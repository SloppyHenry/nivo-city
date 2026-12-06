extends "res://tests/test_case.gd"
## NetLink and NetServer over localhost: delivery, limits, disconnecting, TLS, names.

const WAIT_MS := 5000

var _server: NetServer
var _guests: Array[NetLink] = []
var _accepted: Array[NetLink] = []
## Received per connection.
var _got: Dictionary = {}
var _reasons: Dictionary = {}


func before_each() -> void:
	_server = NetServer.new()
	_guests = []
	_accepted = []
	_got = {}
	_reasons = {}
	_server.connected.connect(
		func(link: NetLink) -> void:
			_accepted.append(link)
			_watch(link)
	)


func after_each() -> void:
	for link: NetLink in _guests + _accepted:
		link.close()
	_server.stop()


func _watch(link: NetLink) -> void:
	_got[link] = []
	link.message_received.connect(func(msg: Dictionary) -> void: _got[link].append(msg))
	link.closed.connect(func(reason: String) -> void: _reasons[link] = reason)


func _join(tls: TLSOptions = null) -> NetLink:
	var link := NetLink.connect_to("127.0.0.1", _server.port(), tls)
	_guests.append(link)
	_watch(link)
	return link


## Polls all ends until [param done] is true.
func _pump(done: Callable) -> bool:
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < WAIT_MS:
		_server.poll()
		for link: NetLink in _guests + _accepted:
			link.poll()
		if done.call():
			return true
		OS.delay_msec(1)
	return false


func _count(link: NetLink) -> int:
	return (_got[link] as Array).size()


func test_both_directions_keep_order() -> void:
	assert_eq(_server.listen(0), OK)
	var guest := _join()
	for i: int in 5:
		assert_true(guest.send_request(GameMessage.hello(i, "anna")), "wartet bis offen")
	assert_true(_pump(func() -> bool: return _accepted.size() == 1 and _count(_accepted[0]) == 5))
	var ids: Array = (_got[_accepted[0]] as Array).map(
		func(m: Dictionary) -> int: return m["anfrage_id"]
	)
	assert_eq(ids, [0, 1, 2, 3, 4])
	_accepted[0].send_request(GameMessage.error("x", "y"))
	assert_eq(_count(guest), 0, "nie sofort")
	assert_true(_pump(func() -> bool: return _count(guest) == 1))
	assert_true(guest.bytes_sent > 0 and guest.bytes_received > 0)


func test_forwarded_origin_only_with_signature() -> void:
	assert_eq(_server.listen(0), OK)
	FernOrigin.secret = "g".repeat(32)
	var now := int(Time.get_unix_time_from_system())
	var mac := FernOrigin.mac(FernOrigin.secret, "198.51.100.4", now)
	var query := "?fern_ip=198.51.100.4&fern_zeit=%d&fern_mac=%s" % [now, mac]
	for q: String in [query, query.replace("100.4", "100.5")]:
		var link := NetLink.new()
		link._ws.connect_to_url("ws://127.0.0.1:%d/%s" % [_server.port(), q])
		_guests.append(link)
		_watch(link)
	assert_true(_pump(func() -> bool: return _accepted.size() == 2 and _accepted.all(_is_open)))
	FernOrigin.secret = ""
	var ips := _accepted.map(func(l: NetLink) -> String: return l.remote_ip)
	ips.sort()
	assert_eq(ips, ["127.0.0.1", "198.51.100.4"], "falsche Unterschrift: TCP-Gegenstelle")


func _is_open(link: NetLink) -> bool:
	return link.is_open()


func test_two_guests_have_own_links() -> void:
	_server.listen(0)
	var a := _join()
	assert_true(_pump(func() -> bool: return _accepted.size() == 1))
	var b := _join()
	assert_true(_pump(func() -> bool: return _accepted.size() == 2 and b.is_open()))
	_accepted[1].send_request(GameMessage.error("nur_b", "y"))
	assert_true(_pump(func() -> bool: return _count(b) == 1))
	assert_eq(_count(a), 0)


func test_long_message_is_dropped() -> void:
	_server.listen(0)
	var guest := _join()
	assert_true(_pump(func() -> bool: return _accepted.size() == 1 and guest.is_open()))
	_accepted[0].max_incoming = 100
	guest.send_request(GameMessage.hello(1, "a".repeat(200)))
	guest.send_request(GameMessage.hello(2, "anna"))
	assert_true(_pump(func() -> bool: return _count(_accepted[0]) == 1))
	assert_eq(_accepted[0].dropped, 1)


func test_binary_packet_closes() -> void:
	_server.listen(0)
	var guest := _join()
	assert_true(_pump(func() -> bool: return _accepted.size() == 1 and guest.is_open()))
	guest._ws.send(PackedByteArray([1, 2, 3]))
	assert_true(_pump(func() -> bool: return _reasons.has(guest)))
	assert_true(str(_reasons[guest]).begins_with("Binär"), str(_reasons[guest]))


## Messages right before closing may be dropped by the [WebSocketPeer] at the receiver
## under some circumstances; the closing reason is reliable.
func test_close_reason_reaches_other_side() -> void:
	_server.listen(0)
	var guest := _join()
	assert_true(_pump(func() -> bool: return _accepted.size() == 1 and guest.is_open()))
	_accepted[0].send_request(GameMessage.error("voll", "Der Server ist voll"))
	_accepted[0].close("Der Server ist voll – später noch einmal")
	assert_true(_pump(func() -> bool: return _reasons.has(guest) and _accepted[0].is_closed()))
	assert_eq(_reasons[guest], "Der Server ist voll – später noch einmal")


func test_nobody_listening_reports_closed() -> void:
	_server.listen(0)
	var port := _server.port()
	_server.stop()
	var link := NetLink.connect_to("127.0.0.1", port)
	_guests.append(link)
	_watch(link)
	assert_true(_pump(func() -> bool: return _reasons.has(link)))
	assert_eq(_reasons[link], NetLink.NO_ANSWER)


func test_tls_round_trip() -> void:
	var before := NetTls.dir
	NetTls.dir = "user://tls_test"
	var options := NetTls.server_options()
	assert_true(options != null, "Zertifikat erzeugt")
	assert_eq(_server.listen(0, options), OK)
	var here := ServerAddress.parse("wss://127.0.0.1:1", 0)
	var guest := _join(NetTls.client_options(here))
	guest.send_request(GameMessage.hello(1, "anna"))
	assert_true(_pump(func() -> bool: return _accepted.size() == 1 and _count(_accepted[0]) == 1))
	for file: String in [NetTls.CERT, NetTls.KEY]:
		DirAccess.remove_absolute(NetTls.dir.path_join(file))
	DirAccess.remove_absolute(NetTls.dir)
	NetTls.dir = before


func test_addresses() -> void:
	var cases := {
		"192.168.1.5": "ws://192.168.1.5:24560",
		" haus.local:25000 ": "ws://haus.local:25000",
		"wss://spiel.example.org": "wss://spiel.example.org:443",
		"WSS://spiel.example.org:8443/stadt/": "wss://spiel.example.org:8443/stadt",
		"ws://rechner": "ws://rechner:24560",
		"::1": "ws://[::1]:24560",
		"[fe80::2]:9000": "ws://[fe80::2]:9000",
	}
	for text: String in cases:
		var to := ServerAddress.parse(text, 24560)
		assert_eq("" if to == null else to.url(), cases[text], text)
	for bad: String in ["", "http://a", "a b", "[::1", "rechner:abc", "rechner:99999", "wss://"]:
		assert_eq(ServerAddress.parse(bad, 24560), null, bad)
	assert_true(ServerAddress.parse("wss://localhost", 1).is_loopback())
	assert_false(ServerAddress.parse("wss://spiel.example.org", 1).is_loopback())
	var plain := ServerAddress.parse("haus.local", 24560)
	assert_eq(plain.key(), TokenStore.server_key("haus.local", 24560))


func test_player_names() -> void:
	for ok: String in ["Anna", "Jörg Groß", "x_9-y", "  Ben  ", "ÄÖÜ"]:
		assert_eq(PlayerName.problem(ok), "", ok)
	for bad: String in ["ab", "a".repeat(17), "Eve!", "a\tb", "Lokal", "   "]:
		assert_false(PlayerName.is_valid(bad), bad)
	assert_eq(PlayerName.id_of(" Jörg "), "jörg")


func test_network_settings_survive_and_stay_in_range() -> void:
	var data := SettingsData.new()
	data.network.player_name = "Anna"
	data.network.port = 70000
	data.network.address = "  "
	var back := SettingsData.from_config(data.to_config()).network
	assert_eq(back.player_name, "Anna")
	assert_eq(back.port, 65535)
	assert_eq(back.address, "127.0.0.1")
