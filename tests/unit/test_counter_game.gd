extends "res://tests/test_case.gd"
## The counter mini-game `theke` through the server. The rules are tested in Rust.

var _core: ServerCore
var _now: int = 1_800_000_000


func before_each() -> void:
	_now = 1_800_000_000
	_core = ServerCore.new()
	_core.wall_clock = func() -> int: return _now
	_core.handle(GameMessage.hello(1, "anna", "Anna"))


func _round() -> Dictionary:
	return _core.record("anna").leben.get("minispiel", {})


func test_a_perfect_round_pays_tips_and_fills_the_inventory() -> void:
	if not LifeRules.available():
		return
	_core.handle(LifeMessage.start_shift(2, "anna", "pommesbude"))
	var started := _core.handle(LifeMessage.minigame(3, "anna", "starten", "theke"))
	assert_eq(str(started[0]["typ"]), LifeMessage.LEBEN_GEAENDERT)
	assert_true(CounterPanel.running(_round()))
	var served: Array = _round()["bestellungen"]
	var cash := _core.record("anna").wallet.cash
	_now += 20
	_core.handle(LifeMessage.minigame(4, "anna", "beenden", "theke", served))
	assert_eq(_core.record("anna").wallet.cash, cash + 16)
	assert_eq(int(_round()["ergebnis"]["treffer"]), 4)
	var items: Array = _core.record("anna").leben["inventar"]
	assert_eq(items.size(), 2)


func test_no_round_without_the_shift() -> void:
	if not LifeRules.available():
		return
	var refused := _core.handle(LifeMessage.minigame(2, "anna", "starten", "theke"))
	assert_eq(str(refused[0]["code"]), LifeDesk.ERR_LIFE)
	var bad := _core.handle(LifeMessage.minigame(3, "anna", "zaubern", "theke"))
	assert_eq(str(bad[0]["code"]), LifeDesk.ERR_LIFE)


func test_the_card_shows_the_current_order_and_the_result() -> void:
	var game := {"start": 100, "seed": 1.0, "bestellungen": [[0, 2], [1]]}
	var text := CounterPanel.text_for(game, [], [3], 110)
	assert_true(text.contains("Kunde will: Pommes + Cola"))
	assert_true(text.contains("Tablett: Mayo"))
	assert_true(text.contains("Noch 50 s"))
	game["ergebnis"] = {"treffer": 2, "trinkgeld": 8, "gegenstaende": []}
	assert_false(CounterPanel.running(game))
	assert_true(CounterPanel.text_for(game, [], [], 110).contains("2 von 4"))
