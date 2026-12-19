extends "res://tests/test_case.gd"
## Inventory actions: dropping and selling items through JobDesk / LifeRules and InventoryPanel.


func test_sell_and_drop_items_via_server() -> void:
	if not LifeRules.available():
		return
	var core := ServerCore.new()
	core.wall_clock = func() -> int: return 1_800_000_000
	core.handle(GameMessage.hello(1, "anna", "Anna"))
	var player := core.record("anna")
	# Give the player 2 pommes and 1 paket by taking an order or seeding life directly.
	player.leben["inventar"] = [
		{"id": "pommes", "anzahl": 2},
		{"id": "paket", "anzahl": 1},
	]
	var before_cash := player.wallet.cash
	# Sell 1 pommes -> +4 CR, 1 pommes left.
	var sell_msg := LifeMessage.item_action(1, player.id, "verkaufen", "pommes", 1)
	var out := JobDesk.answer(core, sell_msg, player)
	assert_true(out.size() >= 2, "selling emits life and money updates")
	assert_eq(player.wallet.cash, before_cash + 4, "selling pommes pays 4 CR")
	# Drop remaining 1 pommes -> no extra money, pommes gone.
	var drop_msg := LifeMessage.item_action(2, player.id, "wegwerfen", "pommes", 1)
	JobDesk.answer(core, drop_msg, player)
	assert_eq(player.wallet.cash, before_cash + 4, "dropping pays nothing")
	# Selling unsellable paket is refused.
	var bad_msg := LifeMessage.item_action(3, player.id, "verkaufen", "paket", 1)
	var bad_out := JobDesk.answer(core, bad_msg, player)
	assert_eq(str(bad_out[-1]["typ"]), GameMessage.FEHLER, "unsellable item returns error")


func test_inventory_panel_shows_prices_and_controls() -> void:
	var life := {
		"inventar":
		[
			{"id": "pommes", "name": "Pommes-Tüte", "anzahl": 2, "preis": 4},
			{"id": "paket", "name": "Paket", "anzahl": 1, "preis": 0},
		]
	}
	var text := InventoryPanel.text_for(life, 0, 0, 0, 0)
	assert_true(
		text.contains("▸  2 × Pommes-Tüte · 4 Gelt"), "selected item shows cursor and price"
	)
	assert_true(text.contains("   1 × Paket"), "unsellable item omits price")
	assert_true(text.contains("[V] verkaufen"), "items tab shows sell hint")


func test_sweep_minigame_panel_text() -> void:
	assert_eq(CounterPanel.game_for_job("strasse_kehren"), "kehren")
	assert_eq(CounterPanel.game_for_job("pommesbude"), "theke")
	var game := {
		"spiel": "kehren",
		"start": 1000,
		"bestellungen": [[0, 2]],
	}
	var text := CounterPanel.text_for(game, [], [0], 1010)
	assert_true(text.contains("KEHREN  [K]"), "sweep title shown")
	assert_true(text.contains("Auf dem Gehweg: Laub + Dosen"), "sweep items shown")
	assert_true(text.contains("Eingesammelt: Laub"), "collected sweep items shown")
