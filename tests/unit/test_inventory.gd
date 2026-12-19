extends "res://tests/test_case.gd"
## Inventory and NPC orders in the section `leben`: kept through the world file, shown in the HUD.
## The rules themselves are tested in Rust (`cargo test`).

var _core: ServerCore


func before_each() -> void:
	_core = ServerCore.new()
	_core.wall_clock = func() -> int: return 1_800_000_000
	_core.handle(GameMessage.hello(1, "anna", "Anna"))


func test_items_survive_the_world_file() -> void:
	if not LifeRules.available():
		return
	_core.record("anna").leben["inventar"] = [{"id": "pommes", "anzahl": 3}]
	_core.leave("anna")
	var stored: Dictionary = JSON.parse_string(JSON.stringify(WorldStore.capture(_core)))
	var next := ServerCore.new()
	next.wall_clock = func() -> int: return 1_800_000_100
	WorldStore.apply(next, stored)
	var welcome := next.handle(GameMessage.hello(3, "anna", "Anna"))[0]
	var items: Array = welcome["zustand"]["leben"]["inventar"]
	assert_eq(items.size(), 1)
	assert_eq(int(items[0]["anzahl"]), 3)
	assert_eq(str(items[0]["name"]), "Pommes-Tüte")


func test_unknown_items_are_dropped_on_load() -> void:
	if not LifeRules.available():
		return
	var life := LifeRules.sanitize({"inventar": [{"id": "raumschiff", "anzahl": 1}]})
	assert_eq((life["inventar"] as Array).size(), 0)


func test_the_panel_lists_items() -> void:
	var life := {"inventar": [{"id": "leine", "name": "Hundeleine", "anzahl": 1}]}
	assert_true(InventoryPanel.text_for(life).contains(" 1 × Hundeleine"))
	assert_true(InventoryPanel.text_for({}).contains(InventoryPanel.EMPTY))


func test_an_npc_order_hands_items_over_and_pays() -> void:
	if not LifeRules.available():
		return
	var taken := _core.handle(LifeMessage.npc_order(2, "anna", "annehmen", "pakete_kalle"))
	assert_eq(str(taken[0]["typ"]), LifeMessage.LEBEN_GEAENDERT)
	var life: Dictionary = taken[0]["leben"]
	assert_eq(str(life["npc_auftrag"]["id"]), "pakete_kalle")
	assert_eq(int(life["inventar"][0]["anzahl"]), 3)
	var cash := _core.record("anna").wallet.cash
	var done := _core.handle(LifeMessage.npc_order(3, "anna", "abgeben"))
	assert_true(
		done.any(func(m: Dictionary) -> bool: return m["typ"] == GameMessage.GELD_GEAENDERT)
	)
	assert_eq(_core.record("anna").wallet.cash, cash + 35)
	assert_false(_core.record("anna").leben.has("npc_auftrag"))


func test_npc_orders_refuse_nonsense() -> void:
	if not LifeRules.available():
		return
	var bad := _core.handle(LifeMessage.npc_order(2, "anna", "stehlen", "pakete_kalle"))
	assert_eq(str(bad[0]["code"]), LifeDesk.ERR_LIFE)
	var none := _core.handle(LifeMessage.npc_order(3, "anna", "abgeben"))
	assert_eq(str(none[0]["code"]), LifeDesk.ERR_LIFE)
	var stranger := _core.handle(LifeMessage.npc_order(4, "anna", "annehmen", "pommes_bauhof"))
	assert_eq(str(stranger[0]["code"]), LifeDesk.ERR_LIFE)


func test_the_order_card_maps_keys_to_requests() -> void:
	var life := {"npc_angebot": [{"id": "a", "titel": "A", "lohn": 5}]}
	assert_eq(OrderPanel.action_for(_key(KEY_1), life), ["annehmen", "a"])
	assert_eq(OrderPanel.action_for(_key(KEY_2), life), [])
	life["npc_auftrag"] = {"id": "a", "titel": "A"}
	assert_eq(OrderPanel.action_for(_key(KEY_ENTER), life), ["abgeben", ""])
	assert_true(OrderPanel.text_for(life, "Nein").contains("! Nein"))


func _key(code: Key) -> InputEventKey:
	var key := InputEventKey.new()
	key.physical_keycode = code
	key.pressed = true
	return key


func test_the_tabs_show_property_money_and_reputation() -> void:
	var life := {
		"ruf": {"ansehen": 22.0, "strassenruf": 3.0},
		"immobilien": [{"id": "wg", "typ": "wg_zimmer", "x": 12.0, "z": -4.0}],
		"fahrzeuge":
		[{"id": "rad", "typ": "e_roller", "modell": "platzhalter", "akku": 80, "akku_max": 300}],
	}
	var estates := InventoryPanel.text_for(life, 1)
	assert_true(estates.contains("1 Immobilie(n)"))
	assert_true(estates.contains("Wg Zimmer  (x 12 · z -4)"))
	assert_true(InventoryPanel.text_for(life, 2).contains("E Roller · platzhalter · Akku 80 %"))
	var money := InventoryPanel.text_for(life, 3, 150, 900)
	assert_true(money.contains("Bargeld 150 Gelt") and money.contains("Konto   900 Gelt"))
	assert_true(money.contains("Ansehen 22 · Straßenruf 3"))
	assert_true(InventoryPanel.text_for({}, 1).contains(InventoryPanel.EMPTY))
