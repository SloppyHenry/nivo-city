extends "res://tests/test_case.gd"
## App store, messages and privacy on the game server; pings over iroh.

var _core: ServerCore
var _hub: ServerHub
var _desk: CompanionDesk
var _out: Array[Dictionary] = []


## An iroh line without the library: only remembers what is sent.
class QuietIroh:
	extends IrohGameLink
	var asked: Array[String] = []

	func send_request(msg: Dictionary) -> bool:
		asked.append(str(msg["typ"]))
		return true

	func poll() -> void:
		pass

	func close(_reason: String = "") -> void:
		pass


func before_each() -> void:
	_out.clear()
	_core = ServerCore.new()
	_core.wall_clock = func() -> int: return 1_800_000_000
	_hub = ServerHub.new(_core)
	_desk = CompanionDesk.new(_hub, func(m: Dictionary) -> void: _out.append(m))
	for id: String in ["k1", "k2"]:
		_desk.take({"typ": "companion_an", "konto": id, "nick": id, "verbindung": 1})
	_out.clear()


func _ask(account: String, request: Dictionary) -> void:
	var wire: Variant = JSON.parse_string(JSON.stringify(request))
	_desk.take({"typ": "companion_anfrage", "konto": account, "verbindung": 1, "nachricht": wire})


func _sent(type: String) -> Array:
	return _out.filter(func(m: Dictionary) -> bool: return m["nachricht"]["typ"] == type)


func test_a_paid_app_takes_money_once() -> void:
	if not PhoneRules.available():
		return
	_ask("k1", PhoneMessage.change_app(1, "k1", "wuerfel", true))
	assert_eq(_core.record("k1").wallet.cash, 180)
	assert_true(_core.record("k1").handy["installiert"].has("wuerfel"))
	_ask("k1", PhoneMessage.change_app(2, "k1", "wuerfel", false))
	_ask("k1", PhoneMessage.change_app(3, "k1", "wuerfel", true))
	assert_eq(_core.record("k1").wallet.cash, 180)
	_out.clear()
	_ask("k1", LifeMessage.phone(4, "k1", {"installiert": ["neonlicht"]}))
	assert_eq(_sent(GameMessage.FEHLER).size(), 1)


func test_messages_reach_both_sides_and_are_saved() -> void:
	if not PhoneRules.available():
		return
	_ask("k1", PhoneMessage.send(1, "k1", "k2", "Hallo"))
	var got := _sent(PhoneMessage.NACHRICHT_NEU)
	assert_eq(got.map(func(m: Dictionary) -> String: return m["konto"]), ["k1", "k2"])
	assert_eq(str(got[1]["nachricht"]["nachricht"]["von"]), "k1")
	var record := _core.record("k2")
	assert_false(record.to_dict().has("post"))
	var back := PlayerRecord.new("k2")
	back.restore(ServerSections.sanitize(record.to_dict(true)))
	assert_eq(back.post["nachrichten"].size(), 1)


func test_a_mute_covers_private_messages() -> void:
	_hub.chat.muted["k1"] = Time.get_unix_time_from_system() + 100.0
	_ask("k1", PhoneMessage.send(1, "k1", "k2", "Hallo"))
	assert_eq(_sent(GameMessage.FEHLER).size(), 1)
	assert_true(_core.record("k2").post.is_empty())


func test_the_directory_respects_privacy() -> void:
	if not PhoneRules.available():
		return
	_ask("k2", LifeMessage.phone(1, "k2", {"datenschutz": {"online_sichtbar": false}}))
	_out.clear()
	_ask("k1", PhoneMessage.players(2, "k1"))
	var entry: Dictionary = _sent(PhoneMessage.SPIELER)[0]["nachricht"]["liste"][0]
	assert_eq(str(entry["id"]), "k2")
	assert_false(entry.has("online"))
	assert_false(entry.has("ansehen"))


func test_an_iroh_client_pings_on_its_own() -> void:
	var link := QuietIroh.new()
	var client := GameClient.new()
	client.setup(link, "k1", "Anna")
	client.state.welcomed = true
	# One frame counts at most one second.
	for i: int in int(GameClient.PING_SECONDS) + 1:
		client._process(1.0)
	assert_true(link.asked.has(GameMessage.PING))
	client.free()
