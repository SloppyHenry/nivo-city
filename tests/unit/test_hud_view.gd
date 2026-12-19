extends "res://tests/test_case.gd"
## HUD: values from the snapshot, styles, test booking shown only after two frames.


func test_info_from_state() -> void:
	assert_false(HudInfo.of(ClientState.new(), 0)["shown"])
	var state := ClientState.new()
	state.welcomed = true
	state.name = "Kira"
	state.cash = 200
	state.bank = 1120
	state.clock_seconds = 30.0
	state.life = {
		"ruf": {"ansehen": 34.0, "strassenruf": 12.0},
		"schicht": {"name": "Pommesbude", "start": 0.0, "ende": 100.0},
		"npc_auftrag": {"id": "a", "titel": "Paket zum Hafen"},
	}
	var info := HudInfo.of(state, 25)
	assert_eq(HudInfo.clock_cash(info), "21:30 · 200 Gelt")
	assert_eq(info["bank"], "1.120 Gelt")
	assert_eq(info["standing"], 34)
	assert_eq(info["street"], 12)
	assert_eq(info["shift_left"], "1:15")
	assert_almost_eq(info["shift_progress"], 0.25)
	assert_eq(info["goal"], "Auftrag: Paket zum Hafen")


func test_goal_and_money_texts() -> void:
	assert_eq(HudInfo.goal({}), "")
	assert_eq(HudInfo.goal({"npc_angebot": [{}, {}]}), "2 Angebote [J]")
	assert_eq(HudInfo.cr(0), "0 Gelt")
	assert_eq(HudInfo.cr(250000), "250.000 Gelt")
	assert_eq(HudInfo.cr(-1500), "-1.500 Gelt")
	assert_eq(UiFormat.money(1250, "en"), "1,250 CR")


func test_every_style_draws_the_info() -> void:
	var state := ClientState.new()
	state.welcomed = true
	var info := HudInfo.of(state, 0)
	for style: int in SettingsOptions.HUD_STYLE_VALUES:
		var body := HudView.body_for(style)
		body.show_info(info)
		assert_true(body.visible, "Stil %d sichtbar" % style)
		body.show_info({"shown": false})
		assert_false(body.visible, "Stil %d versteckt" % style)
		body.free()
	var plain := HudView.body_for(SettingsOptions.HudStyle.SCHLICHT)
	assert_true(plain is HudFramed)
	plain.free()


func test_date_place_and_slots() -> void:
	assert_eq(HudInfo.date_text(0.0), "Di, 10. Dez. 2030")
	assert_eq(HudInfo.date_text(180.0), "Mi, 11. Dez. 2030", "ab Mitternacht der nächste Tag")
	assert_eq(HudInfo.place({}), HudInfo.CITY)
	var items := []
	for i: int in 10:
		items.append({"id": "x%d" % i, "anzahl": i + 1})
	var slots := HudInfo.slots(items)
	assert_eq(slots.size(), HudInfo.SLOTS)
	assert_eq(slots[2], {"id": "x2", "name": "x2", "count": 3})
	assert_eq(HudFramed.coords_text(Vector2(124.5, 78.25)), "X: 124.5  Y: 78.2")


func test_test_booking_appears_later_not_at_once() -> void:
	var frame: Array[int] = [1]
	var ends := LocalLink.pair(func() -> int: return frame[0])
	var host := GameHost.new()
	host.setup(ends[1])
	var client := GameClient.new()
	client.setup(ends[0])
	var view := HudView.new()
	client.state_changed.connect(view.show_state)
	client._ready()
	var step := func() -> void:
		frame[0] += 1
		host._process(0.0)
		client._process(0.0)
	step.call()
	step.call()
	assert_eq(HudInfo.clock_cash(view.info), "21:00 · 200 Gelt")
	client.request_test_booking()
	assert_eq(HudInfo.clock_cash(view.info), "21:00 · 200 Gelt", "nicht sofort")
	step.call()
	assert_eq(HudInfo.clock_cash(view.info), "21:00 · 200 Gelt", "Anfrage beim Server")
	step.call()
	assert_eq(HudInfo.clock_cash(view.info), "21:00 · 210 Gelt")
	view.free()
	host.free()
	client.free()


func test_card_title_split() -> void:
	assert_eq(HudCard.split("INVENTAR  [I]\n(leer)"), ["Inventar", "I", "(leer)"])
	assert_eq(HudCard.split("AUFTRÄGE  [J]"), ["Aufträge", "J", ""])
	assert_eq(HudCard.split("Ohne Taste\na\nb"), ["Ohne taste", "", "a\nb"])
