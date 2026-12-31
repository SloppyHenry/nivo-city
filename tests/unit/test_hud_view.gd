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
	assert_eq(HudInfo.goal({"npc_angebot": [{}, {}]}), "", "Angebote sind kein Kasten")
	assert_eq(HudInfo.offers({"npc_angebot": [{"id": "a"}, {"id": "b"}]}), ["a", "b"])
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
	var own := MapData.new()
	own.map_name = "Hafenstadt"
	var dir_before := MapSource.active_dir
	MapSource.active_dir = "user://karten/hud_test"
	MapSource._cache[MapSource.active_dir] = own
	assert_eq(HudInfo.place({}), "Hafenstadt", "eigene Karte zeigt ihren Namen")
	MapSource._cache.erase(MapSource.active_dir)
	MapSource.active_dir = dir_before
	var items := []
	for i: int in 10:
		items.append({"id": "x%d" % i, "anzahl": i + 1})
	var slots := HudInfo.slots(items)
	assert_eq(slots.size(), HudInfo.SLOTS)
	assert_eq(slots[2], {"id": "x2", "name": "x2", "count": 3})
	assert_eq(HudRightColumn.coords_text(Vector2(124.5, 78.25)), "X: 124.5  Y: 78.2")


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


func test_offer_lamp_lights_for_new_offers_until_seen() -> void:
	var lamp := OfferLamp.new()
	assert_false(lamp.is_lit())
	lamp.show_offers(["a", "b"], false)
	assert_true(lamp.is_lit(), "neue Angebote")
	lamp.acknowledge()
	assert_false(lamp.is_lit(), "Menü geöffnet")
	lamp.show_offers(["a", "b"], false)
	assert_false(lamp.is_lit(), "nichts Neues")
	lamp.show_offers(["a", "c"], false)
	assert_true(lamp.is_lit(), "ausgetauscht bei gleicher Anzahl")
	lamp.show_offers(["a", "c"], true)
	assert_false(lamp.is_lit(), "Mission läuft")


func test_orders_menu_switches_the_lamp_off() -> void:
	var view := HudView.new()
	var panel := Control.new()
	panel.visible = false
	view.watch_orders(panel)
	var state := ClientState.new()
	state.welcomed = true
	state.life = {"npc_angebot": [{"id": "a"}]}
	view.show_state(state)
	assert_true(view.info["lamp"])
	panel.visible = true
	assert_false(view.info["lamp"], "beim Öffnen aus")
	state.life = {"npc_angebot": [{"id": "a"}, {"id": "b"}]}
	view.show_state(state)
	panel.visible = false
	view.show_state(state)
	assert_false(view.info["lamp"], "bei offenem Menü gesehen")
	state.life = {"npc_angebot": [{"id": "c"}]}
	view.show_state(state)
	assert_true(view.info["lamp"], "neues Angebot meldet sich")
	view.free()
	panel.free()


func test_battery_only_in_the_own_car() -> void:
	var view := HudView.new()
	var own := [false]
	view.own_car = func() -> bool: return own[0]
	var state := ClientState.new()
	state.welcomed = true
	view.show_state(state)
	view.show_pose(Vector2.ZERO, 0.0, PlayerModeSwitch.Mode.AUTO)
	assert_false(view.info["driving"], "fremdes Auto")
	own[0] = true
	view.show_pose(Vector2.ZERO, 0.0, PlayerModeSwitch.Mode.AUTO)
	assert_true(view.info["driving"])
	view.show_pose(Vector2.ZERO, 0.0, PlayerModeSwitch.Mode.FUSS)
	assert_false(view.info["driving"])
	view.free()


func test_sky_icon_follows_weather() -> void:
	var clear := {"wolken": 0.1, "regen": 0.0, "schnee": 0.0}
	assert_eq(HudInfo.sky(clear), &"moon")
	assert_eq(HudInfo.sky({"wolken": 0.9}), &"cloud")
	assert_eq(HudInfo.sky({"regen": 0.5}), &"rain")
	assert_eq(HudInfo.sky({"schnee": 0.5}), &"snow")


func test_lamp_and_mission_reach_the_body() -> void:
	var body := HudView.body_for(SettingsOptions.HudStyle.NEON) as HudFramed
	var info := {"shown": true, "name": "A", "has_rep": false, "standing": 0, "street": 0}
	info.merge({"cash": "1", "bank": "", "clock": "21:19", "shift": "", "shift_left": ""})
	info.merge({"shift_progress": 0.0, "goal": "", "lamp": true, "car": {}})
	body.show_info(info)
	assert_true(body.find_child("OfferLamp", true, false).visible)
	assert_false(body._right._mission_box.visible, "kein Kasten ohne Mission")
	info["driving"] = true
	info["lamp"] = false
	info["goal"] = "Auftrag: X"
	body.show_info(info)
	assert_false(body.find_child("OfferLamp", true, false).visible)
	assert_true(body._right._mission_box.visible)
	body.free()


func test_speedometer_texts_and_battery_colour() -> void:
	var car := {"akku": 82, "reichweite_m": 12345, "laedt": false}
	assert_eq(Speedometer.range_text(car, "de_DE"), "12,3 km")
	assert_eq(Speedometer.range_text(car, "en"), "12.3 km")
	car["laedt"] = true
	assert_eq(Speedometer.range_text(car, "en"), "charging")
	assert_eq(Speedometer.kmh(-10.0), 36, "rückwärts ohne Vorzeichen")


func test_every_speed_display_style_draws_with_and_without_battery() -> void:
	for id: String in SpeedoStyles.IDS:
		var face := SpeedoStyles.make(id)
		face.set_values(188, 1.0, 5, "1,0 km")
		assert_eq(face.battery_color(), NeonPalette.TUNNEL_SHOW, id)
		var with_battery := face.custom_minimum_size
		face.set_values(0, 0.0, -1, "")
		assert_true(face.custom_minimum_size.y <= with_battery.y and not face.is_low(), id)
		face.free()
	assert_eq(SpeedoStyles.names("en").size(), SpeedoStyles.IDS.size())


func test_menu_list_height_fits_the_window() -> void:
	assert_eq(MenuScreen.list_height(400.0, 10000.0, 1000.0, 100.0), 400.0, "genug Platz")
	assert_eq(MenuScreen.list_height(400.0, 200.0, 1000.0, 100.0), 200.0, "Obergrenze")
	var flat := MenuScreen.list_height(400.0, 10000.0, 240.0, 100.0)
	assert_true(flat < 400.0 and flat <= 240.0 - 100.0, "flaches Fenster scrollt")
	assert_true(MenuScreen.list_height(400.0, 10000.0, 50.0, 100.0) >= 40.0, "nie ganz weg")


func test_long_menu_stays_inside_the_window() -> void:
	var menu := MenuScreen.new("Test")
	for i: int in 30:
		menu.add_button("Eintrag %d" % i, func() -> void: pass)
	# Outside the tree minimum sizes stay cached: the frame is measured with an empty list.
	var frame := menu.panel.get_combined_minimum_size().y
	menu.set_anchors_preset(Control.PRESET_TOP_LEFT)
	for height: float in [360.0, 540.0]:
		menu.size = Vector2(640.0, height)
		menu.limit_height(10000.0)
		var total := frame + menu._scroll.custom_minimum_size.y
		assert_true(total <= height, "Panel %.0f in %.0f" % [total, height])
		assert_true(total > height * 0.8, "nutzt die Höhe: %.0f" % total)
	menu.free()
