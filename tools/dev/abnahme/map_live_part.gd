extends RefCounted
## Part of map_live_run.gd in the editor: switch, watching, pause, stop and take-back with real
## input while the map server builds the town. [param t] is the running script.


static func run(t: Object) -> void:
	await _switch_on(t)
	if t.bm.get_node_or_null("MapLive") == null:
		return
	await _watch(t)
	await _pause(t)
	await _stop_with_pad(t)
	await _take_back(t)
	await _rest_of_town(t)
	await _play_mode(t)
	await t.key(KEY_F6)
	await t.press(_dialog(t).find_child("BtnSchalter", true, false))
	t.check("ausgeschaltet", not FileAccess.file_exists(MapLive.FILE))
	t.check("Schalter zeigt aus", _switch(t).text == "KI aus", _switch(t).text)
	await t.key(KEY_ESCAPE)


static func _dialog(t: Object) -> Control:
	return t.bm.maps.live


static func _switch(t: Object) -> Button:
	return t.bm.dock.find_child("KISchalter", true, false)


static func _panel_button(t: Object, id: String) -> Button:
	return t.bm.dock.find_child("KI_" + id, true, false)


static func _log(t: Object) -> Object:
	return t.bm.get_node("MapLive").desk.log


static func _switch_on(t: Object) -> void:
	t.check("Schalter zeigt aus", _switch(t).text == "KI aus", _switch(t).text)
	await t.press(_switch(t))
	t.check("Maus: Schalter öffnet den Dialog", _dialog(t).visible)
	t.check("noch aus", t.bm.get_node_or_null("MapLive") == null)
	await t.shot("dialog_aus")
	await t.press(_dialog(t).find_child("BtnKopieren", true, false))
	var text := DisplayServer.clipboard_get()
	t.check("Einrichtung kopiert", text.contains("mcpServers"), text)
	await t.press(_dialog(t).find_child("BtnSchalter", true, false))
	await t.frames(20)
	t.check("Maus: eingeschaltet", t.bm.get_node_or_null("MapLive") != null)
	t.check("Zustand wartet", _switch(t).text == "KI wartet", _switch(t).text)
	await t.shot("dialog_an")
	await t.key(KEY_ESCAPE)
	t.check("Esc schließt", not _dialog(t).visible)
	await t.key(KEY_F6)
	t.check("Taste F6 öffnet", _dialog(t).visible)
	await t.key(KEY_ESCAPE)


static func _build(t: Object, part: String) -> void:
	for a: Array in await t.calls(t.town(part)):
		t.check(a[0], not a[1], a[2])


static func _watch(t: Object) -> void:
	await _build(t, "land")
	await t.shot("land")
	var from: Vector2 = t.bm.cam.target
	await _build(t, "streets")
	t.check("Zustand verbunden", _switch(t).text == "KI verbunden", _switch(t).text)
	t.check("Kamera fährt mit", t.bm.cam.target.distance_to(from) > 50.0, t.bm.cam.target)
	t.check("Kreisverkehr in der Karte", t.bm.map.plazas.size() == 1)
	await t.shot("strassen", 200)
	t.bm.cam.jump_to(Vector2(-200, 50), 90.0)
	await t.shot("kreisverkehr", 120)
	await t.press(_panel_button(t, "follow"))
	t.check("Maus: Kamera bleibt", not MapLiveShow.follow)


static func _pause(t: Object) -> void:
	var list: Array = t.town("town").slice(0, 4)
	await t.press(_panel_button(t, "pause"))
	t.check("Maus: Pause", _switch(t).text == "KI Pause", _switch(t).text)
	var at: Vector2 = t.bm.cam.target
	var pid: int = t.start(list)
	await t.create_timer(4.0).timeout
	t.check("Pause hält die KI an", t.bm.map.zones.is_empty() and OS.is_process_running(pid))
	await t.shot("pause")
	await t.key(KEY_F6, true)
	t.check("Umschalt+F6: weiter", _log(t).gate() == "")
	while t.bm.map.buildings_placed.is_empty() and OS.is_process_running(pid):
		await t.frames(1)
	await t.shot("haeuser_1", 2)
	await t.shot("haeuser_2", 12)
	for a: Array in await t.finish(pid, list):
		t.check(a[0], not a[1], a[2])
	t.check("Häuser gebaut", t.bm.map.buildings_placed.size() > 40)
	t.check("Kamera blieb stehen", t.bm.cam.target == at, t.bm.cam.target)
	await t.shot("haeuser_fertig", 200)
	var show: Object = t.bm.get_node("MapLive").show
	t.check("alles eingeblendet", show._queue.is_empty() and show._hider.hidden_list().is_empty())


## Start opens "Karte", the D-pad goes to "KI-Verbindung", A opens; then the buttons.
static func _pad_action(t: Object, button: String) -> void:
	await t.pad(JOY_BUTTON_START)
	var pop: PopupMenu = t.bm.dock.map_popup()
	await t.frames(6)
	for i: int in 4 * pop.item_count:
		if pop.get_item_text(pop.get_focused_item()).begins_with("KI-Verbindung"):
			break
		await t.pad(JOY_BUTTON_DPAD_DOWN)
	var info := [pop.visible, pop.get_focused_item(), t.root.gui_get_focus_owner()]
	await t.pad(JOY_BUTTON_A)
	await t.frames(6)
	t.check("Pad: Dialog offen", _dialog(t).visible, info)
	var goal: Control = _dialog(t).find_child(button, true, false)
	for i: int in 30:
		if t.root.gui_get_focus_owner() == goal:
			break
		await t.pad(JOY_BUTTON_DPAD_RIGHT)
	t.check("Pad: %s erreicht" % button, t.root.gui_get_focus_owner() == goal)
	await t.pad(JOY_BUTTON_A)
	await t.frames(3)


static func _stop_with_pad(t: Object) -> void:
	await _pad_action(t, "BtnStopp")
	t.check("Pad: gestoppt", _log(t).gate() == "stopped")
	await t.shot("gestoppt")
	await t.pad(JOY_BUTTON_B)
	t.check("Pad: B schließt", not _dialog(t).visible)
	var n: int = t.bm.map.places.size()
	var a: Array = (await t.calls([t.town("town")[4]]))[0]
	t.check("Stopp lehnt ab", a[1] and str(a[2]).contains("stopped the building"), a[2])
	t.check("nichts gebaut", t.bm.map.places.size() == n)
	await _pad_action(t, "BtnPause")
	t.check("Pad: weiter", _log(t).gate() == "")
	await t.pad(JOY_BUTTON_B)


static func _take_back(t: Object) -> void:
	var full: Dictionary = MapState.capture(t.bm.map)
	await t.press(_panel_button(t, "back"))
	await t.frames(60)
	var now: Dictionary = MapState.capture(t.bm.map)
	var empty: bool = now["segments"].is_empty() and now["buildings_placed"].is_empty()
	t.check("Maus: alles zurück", empty and now["plazas"].is_empty() and now["terrain"].is_empty())
	t.check("KI danach gestoppt", _log(t).gate() == "stopped")
	await t.shot("zurueckgenommen")
	await t.key(KEY_Z, false, true)
	await t.frames(90)
	t.check("Strg+Z holt alles wieder", MapState.capture(t.bm.map).hash() == full.hash())
	await t.shot("wieder_da")
	await _pad_action(t, "BtnPause")
	await _pad_action_back(t)


## Take-back with the gamepad, and undone again with X.
static func _pad_action_back(t: Object) -> void:
	await t.pad(JOY_BUTTON_B)
	await t.calls([["stop_add", {"map": "@editor", "art": "bus", "x": -250, "z": -145}]])
	t.check("Halt gesetzt", t.bm.map.stops.size() == 1)
	await _pad_action(t, "BtnZurueck")
	await t.pad(JOY_BUTTON_B)
	await t.frames(30)
	t.check("Pad: nur der neue Schritt zurück", t.bm.map.stops.is_empty())
	t.check("Pad: Stadt bleibt", t.bm.map.segments.size() > 10)
	await t.key(KEY_F6, true)
	t.check("Umschalt+F6: wieder erlaubt", _log(t).gate() == "")


static func _rest_of_town(t: Object) -> void:
	await t.press(_panel_button(t, "follow"))
	for part: Array in [t.town("town").slice(4), t.town("finish")]:
		for a: Array in await t.calls(part):
			t.check(a[0], not a[1], a[2])
	t.check("drei Läden, ein Parkplatz", t.bm.map.places.size() == 4)
	t.check("drei Haltepunkte", t.bm.map.stops.size() == 3)
	t.check("gespeichert", not t.bm.maps.session.dirty)
	print("ML Kamera am Ende ", t.bm.cam.target, " Höhe ", t.bm.cam.height)
	await t.shot("fertig", 200)
	t.bm.cam.jump_to(Vector2(60, 50), 420.0)
	await t.shot("stadt", 150)


## Changes stay refused while playing; how long one would take there is only measured.
static func _play_mode(t: Object) -> void:
	t.bm.enter_play()
	await t.frames(60)
	var a: Array = (await t.calls([t.town("town")[4]]))[0]
	t.check("im Spiel abgelehnt", a[1] and str(a[2]).contains("play mode"), a[2])
	var state: Dictionary = MapState.capture(t.bm.map)
	state["buildings_placed"].pop_back()
	state["segments"].pop_back()
	var t0 := Time.get_ticks_usec()
	t.bm.replace_state("Messung", state)
	var t1 := Time.get_ticks_usec()
	t.bm.roads.rebuild_life()
	var t2 := Time.get_ticks_usec()
	var ms := [(t1 - t0) / 1000.0, (t2 - t1) / 1000.0]
	print("ML Messung im Spiel: Änderung %.0f ms, Verkehr und Bürger neu %.0f ms" % ms)
	t.bm.undo()
	t.bm.roads.rebuild_life()
	t.bm.enter_build()
	await t.frames(60)
