extends "res://tests/test_case.gd"
## Shifts, contacts and the section `leben` on the server. The rules themselves are tested in
## Rust (`cargo test`); without the library only the pass-through is checked.

var _core: ServerCore
var _now: int = 1_800_000_000


func before_each() -> void:
	_now = 1_800_000_000
	_core = ServerCore.new()
	_core.wall_clock = func() -> int: return _now
	_core.handle(GameMessage.hello(1, "anna", "Anna"))


func _types(messages: Array[Dictionary]) -> Array:
	return messages.map(func(m: Dictionary) -> String: return m["typ"])


func test_shift_pays_once_after_the_end() -> void:
	if not LifeRules.available():
		return
	var started := _core.handle(LifeMessage.start_shift(2, "anna", "pommesbude"))
	assert_eq(_types(started), [LifeMessage.LEBEN_GEAENDERT])
	assert_eq(int(started[0]["anfrage_id"]), 2)
	assert_false(GameMessage.encode(started[0]).is_empty())
	var again := _core.handle(LifeMessage.start_shift(3, "anna", "pommesbude"))
	assert_eq(str(again[0]["code"]), LifeDesk.ERR_LIFE)
	_now += 480
	var done := _core.tick(1.0)
	assert_true(_types(done).has(GameMessage.GELD_GEAENDERT))
	_core.tick(1.0)
	assert_eq(_core.record("anna").wallet.cash, 248)
	assert_eq(int(_core.record("anna").leben["ruf"]["ansehen"]), 21)


func test_offline_shift_survives_the_world_file() -> void:
	if not LifeRules.available():
		return
	_core.handle(LifeMessage.start_shift(2, "anna", "strasse_kehren"))
	_core.leave("anna")
	var stored: Dictionary = JSON.parse_string(JSON.stringify(WorldStore.capture(_core)))
	var next := ServerCore.new()
	next.wall_clock = func() -> int: return _now + 86_400
	WorldStore.apply(next, stored)
	var welcome := next.handle(GameMessage.hello(3, "anna", "Anna"))[0]
	assert_eq(int(welcome["zustand"]["geld"]["bar"]), 230)
	assert_false((welcome["zustand"]["leben"] as Dictionary).has("schicht"))
	assert_false(GameMessage.encode(welcome).is_empty())


func test_old_world_without_life_loads() -> void:
	var next := ServerCore.new()
	WorldStore.apply(next, {"spieler": {"ben": {"geld": {"bar": 7, "konto": 0}}}})
	assert_eq(next.record("ben").wallet.cash, 7)
	if LifeRules.available():
		assert_eq(int(next.record("ben").leben["ruf"]["ansehen"]), 20)


func test_contacts_may_be_offline_but_must_exist() -> void:
	if not LifeRules.available():
		return
	var refused := _core.handle(LifeMessage.contact(2, "anna", "ben", true))
	assert_eq(str(refused[0]["code"]), LifeDesk.ERR_LIFE)
	assert_eq(str(_core.handle(LifeMessage.contact(3, "anna", "anna", true))[0]["typ"]), "fehler")
	_core.handle(GameMessage.hello(3, "ben", "Ben"))
	_core.leave("ben")
	var added := _core.handle(LifeMessage.contact(4, "anna", "ben", true))
	var contacts: Array = added[0]["leben"]["kontakte"]
	assert_eq(str(contacts.back()["name"]), "Ben")


func test_bad_fields_are_refused() -> void:
	var msg := LifeMessage.contact(2, "anna", "ben", true)
	msg["merken"] = "ja"
	assert_eq(str(_core.handle(msg)[0]["code"]), ServerCore.ERR_MESSAGE)
	var long := _core.handle(LifeMessage.start_shift(3, "anna", "x".repeat(200)))
	assert_eq(str(long[0]["code"]), LifeDesk.ERR_LIFE)


func test_periodic_state_leaves_life_out() -> void:
	for msg: Dictionary in _core.tick(1.0):
		if msg["typ"] == GameMessage.ZUSTAND:
			assert_false((msg["zustand"] as Dictionary).has("leben"))


func test_pay_goes_to_the_account_when_cash_is_full() -> void:
	if not LifeRules.available():
		return
	var wallet := _core.record("anna").wallet
	wallet.cash = Wallet.MAX_AMOUNT
	_core.handle(LifeMessage.start_shift(2, "anna", "pommesbude"))
	_now += 480
	_core.tick(1.0)
	assert_eq(wallet.bank, 48)
	assert_false(_core.record("anna").leben.has("schicht"))


func test_unpayable_shift_is_kept_and_reported() -> void:
	if not LifeRules.available():
		return
	var wallet := _core.record("anna").wallet
	wallet.cash = Wallet.MAX_AMOUNT
	wallet.bank = Wallet.MAX_AMOUNT
	_core.handle(LifeMessage.start_shift(2, "anna", "pommesbude"))
	_now += 480
	var out := _core.handle(LifeMessage.end_shift(3, "anna"))
	assert_eq(str(out[0]["text"]), LifeDesk.FULL_TEXT)
	assert_true(_core.record("anna").leben.has("schicht"))
	wallet.bank = 0
	_core.tick(1.0)
	assert_eq(wallet.bank, 48)


func test_phone_settings_are_validated_and_saved() -> void:
	if not LifeRules.available():
		return
	var out := _core.handle(LifeMessage.phone(2, "anna", {"modus": "hell"}))
	assert_eq(str(out[0]["typ"]), LifeMessage.HANDY_GEAENDERT)
	assert_false(GameMessage.encode(out[0]).is_empty())
	var bad := _core.handle(LifeMessage.phone(3, "anna", {"modus": "pink"}))
	assert_eq(str(bad[0]["code"]), LifeDesk.ERR_LIFE)
	var stored: Dictionary = JSON.parse_string(JSON.stringify(WorldStore.capture(_core)))
	var next := ServerCore.new()
	WorldStore.apply(next, stored)
	assert_eq(str(next.record("anna").handy["modus"]), "hell")


func test_hud_lines() -> void:
	var life := {
		"ruf": {"ansehen": 21.0, "strassenruf": 0.0},
		"schicht": {"name": "Pommesbude", "ende": 100.0},
	}
	var info := HudInfo.shift(life, 35)
	assert_eq(info["shift"], "Pommesbude")
	assert_eq(info["shift_left"], "1:05")
	assert_eq(HudInfo.shift({}, 0)["shift"], "")
