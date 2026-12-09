extends "res://tests/test_case.gd"
## The order market on the game server: escrow, payout, standing, notes and saving.

var _core: ServerCore
var _hub: ServerHub
var _desk: CompanionDesk
var _out: Array[Dictionary] = []
var _now: int = 1_800_000_000


func before_each() -> void:
	_out.clear()
	_core = ServerCore.new()
	_core.wall_clock = func() -> int: return _now
	_hub = ServerHub.new(_core)
	_desk = CompanionDesk.new(_hub, func(m: Dictionary) -> void: _out.append(m))
	for id: String in ["k1", "k2"]:
		_desk.take({"typ": "companion_an", "konto": id, "nick": id, "verbindung": 1})
	_out.clear()


func _ask(account: String, request: Dictionary) -> void:
	var wire: Variant = JSON.parse_string(JSON.stringify(request))
	_desk.take({"typ": "companion_anfrage", "konto": account, "verbindung": 1, "nachricht": wire})


func _sent(account: String, type: String) -> Array:
	return _out.filter(
		func(m: Dictionary) -> bool: return m["konto"] == account and m["nachricht"]["typ"] == type
	)


func _order(pay: int) -> Dictionary:
	return {"titel": "Dach bauen", "text": "rote Ziegel", "art": "bauen", "lohn": pay, "tage": 2}


func test_escrow_goes_to_the_contractor_with_standing() -> void:
	if not MarketRules.available():
		return
	_ask("k1", MarketMessage.post(1, "k1", _order(80)))
	assert_eq(_core.record("k1").wallet.cash, 120)
	# A second request reads the stored market back (whole numbers as floats).
	_ask("k1", MarketMessage.fetch(9, "k1"))
	var board: Array = _sent("k1", MarketMessage.MARKT_STAND).back()["nachricht"]["auftraege"]
	assert_eq(board.size(), 1)
	if board.is_empty():
		return
	var id := str(board[0]["id"])
	assert_eq(str(board[0]["von_name"]), "k1")
	_ask("k2", MarketMessage.act(2, "k2", id, "annehmen"))
	assert_eq(_sent("k1", PhoneMessage.NACHRICHT_NEU).size(), 1)
	_ask("k2", MarketMessage.act(3, "k2", id, "melden"))
	_ask("k1", MarketMessage.act(4, "k1", id, "bestaetigen"))
	assert_eq(_core.record("k2").wallet.cash, 280)
	assert_eq(int(_core.record("k2").leben["ruf"]["ansehen"]), 21)
	assert_true(_core.market["auftraege"].is_empty())
	_out.clear()
	_ask("k1", MarketMessage.act(5, "k1", id, "bestaetigen"))
	assert_eq(_sent("k1", GameMessage.FEHLER).size(), 1)


func test_posting_needs_the_cash_and_valid_fields() -> void:
	if not MarketRules.available():
		return
	_ask("k1", MarketMessage.post(1, "k1", _order(5000)))
	assert_eq(_sent("k1", GameMessage.FEHLER).size(), 1)
	assert_eq(_core.record("k1").wallet.cash, 200)
	var bad := _order(10)
	bad["art"] = "klauen"
	_ask("k1", MarketMessage.post(2, "k1", bad))
	assert_eq(_sent("k1", GameMessage.FEHLER).size(), 2)
	assert_true(_core.market.get("auftraege", []).is_empty())


func test_expired_orders_refund_and_the_market_is_saved() -> void:
	if not MarketRules.available():
		return
	_ask("k1", MarketMessage.post(1, "k1", _order(50)))
	var saved := WorldStore.capture(_core)
	var other := ServerCore.new()
	WorldStore.apply(other, JSON.parse_string(JSON.stringify(saved)))
	assert_eq(other.market["auftraege"].size(), 1)
	_now += 3 * 86400
	_desk.tick(CompanionDesk.MARKET_SECONDS)
	assert_eq(_core.record("k1").wallet.cash, 200)
	assert_true(_core.market["auftraege"].is_empty())


func test_the_second_rejection_splits_the_escrow() -> void:
	if not MarketRules.available():
		return
	_ask("k1", MarketMessage.post(1, "k1", _order(81)))
	var id := str(_core.market["auftraege"][0]["id"])
	_ask("k2", MarketMessage.act(2, "k2", id, "annehmen"))
	for _round: int in 2:
		_ask("k2", MarketMessage.act(3, "k2", id, "melden"))
		_ask("k1", MarketMessage.act(4, "k1", id, "ablehnen"))
	assert_true(_core.market["auftraege"].is_empty())
	assert_eq(_core.record("k2").wallet.cash, 241)
	assert_eq(_core.record("k1").wallet.cash, 159)
	assert_eq(int(_core.record("k2").leben["ruf"]["ansehen"]), 20)
