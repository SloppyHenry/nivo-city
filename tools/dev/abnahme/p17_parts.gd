extends RefCounted
## Parts of the package 17 window test; [param t] is the running [code]p17_run.gd[/code].

const Spaet := preload("res://tools/dev/abnahme/spaet_klasse.gd")


static func _node(dlg: Node, path: String) -> Control:
	return dlg.get_node_or_null(path) as Control


static func _row_button(dlg: Node, key: String, forward: bool) -> Control:
	return _node(dlg, "Inhalt/Zeile_%s/%s_%s" % [key, "Weiter" if forward else "Zurueck", key])


static func _play(t: Object) -> bool:
	var bm: Node = t.bm
	for i: int in 900:
		if (
			bm.get("mode") == Spaet.of("BuildSwitch").Mode.SPIELEN
			and not Spaet.of("WorldLoadScreen").is_active()
		):
			await t.frames(30)
			return true
		await t.frames(1)
	return false


static func _back(t: Object) -> void:
	await t.key(KEY_B)
	for i: int in 200:
		if t.bm.get("mode") == Spaet.of("BuildSwitch").Mode.BAUEN:
			break
		await t.frames(1)
	if t.bm.get("mode") != Spaet.of("BuildSwitch").Mode.BAUEN:
		print("P17 Hinweis: B führte nicht zurück, enter_build")
		t.bm.call("enter_build")
	await t.frames(30)


static func settings(t: Object) -> void:
	var maps: Object = t.bm.get("maps")
	var dlg: Control = maps.get("settings")
	t.check("Maus: Karteneinstellungen im Menü", await t.menu_mouse("settings") and dlg.visible)
	await t.press(_row_button(dlg, "uhrzeit", true))
	await t.press(_row_button(dlg, "tempo", false))
	for i: int in 4:
		await t.press(_row_button(dlg, "wetter", true))
	await t.shot("einstellungen")
	await t.press(_node(dlg, "Inhalt/BtnZeile/BtnUebernehmen"))
	var env: Dictionary = t.bm.get("map").get("environment")
	t.check(
		"Maus: Werte in der Karte",
		float(env.get("uhrzeit", 0)) == 22.0 and env.get("wetter") == "nebel",
		str(env)
	)
	t.bm.get("b6").call("request_play")
	t.check("Probelauf startet", await _play(t))
	var clock: Object = t.bm.get("game").get("host").call("server_core").get("clock")
	var hours: float = clock.call("hours")
	t.check("Probelauf: Startzeit 22 Uhr", absf(hours - 22.0) < 0.3, "%.2f Uhr" % hours)
	var manual: Dictionary = clock.get("weather").get("manuell", {})
	t.check("Probelauf: Nebel", manual.get("lage") == "nebel", str(manual))
	await t.shot("probelauf_nebel")
	await _back(t)
	t.check(
		"Pad: Start öffnet das Menü, Eintrag mit A", await t.menu_pad("settings") and dlg.visible
	)
	await t.frames(4)
	var list: Variant = Spaet.of("PadMath").focus_list(dlg)
	var first: int = list.find(t.root.gui_get_focus_owner())
	await t.joy(JOY_BUTTON_DPAD_RIGHT)
	var next: int = list.find(t.root.gui_get_focus_owner())
	t.check(
		"Pad: D-Pad rechts genau ein Element",
		first >= 0 and next == first + 1,
		"%d -> %d" % [first, next]
	)
	t.check("Pad: Jahreszeit ▶", await t.pad_press(dlg, _row_button(dlg, "jahreszeit", true)))
	t.check("Pad: Übernehmen", await t.pad_press(dlg, _node(dlg, "Inhalt/BtnZeile/BtnUebernehmen")))
	env = t.bm.get("map").get("environment")
	t.check("Pad: Jahreszeit Frühling", env.get("jahreszeit") == "fruehling", str(env))


static func _apply_edge(t: Object, kind_steps: int, pad: bool) -> void:
	var dlg: Control = t.bm.get("maps").get("settings")
	if pad:
		await t.menu_pad("settings")
		for i: int in kind_steps:
			await t.pad_press(dlg, _row_button(dlg, "rand", true))
		await t.pad_press(dlg, _node(dlg, "Inhalt/BtnZeile/BtnUebernehmen"))
	else:
		await t.menu_mouse("settings")
		for i: int in kind_steps:
			await t.press(_row_button(dlg, "rand", true))
		await t.press(_node(dlg, "Inhalt/BtnZeile/BtnUebernehmen"))
	await t.frames(90)


static func border(t: Object) -> void:
	var bm: Node = t.bm
	var field: Object = bm.get("terrain").get("field")
	var area: Variant = field.area()
	var edge_x: Variant = area.position.x + field.cell
	var mid: Variant = area.get_center()
	var before: Variant = field.height_at(edge_x, mid.y)
	await _apply_edge(t, 1, false)
	var view: Variant = t.root.find_child("Kartenrand", true, false)
	t.check("Maus: Rand Meer", Spaet.of("MapEdge").kind(bm.get("map").get("edge")) == "meer")
	t.check(
		"Meer: Rand unter Wasser",
		field.height_at(edge_x, mid.y) < Spaet.of("HeightField").SEA_LEVEL,
		"%.1f m" % field.height_at(edge_x, mid.y)
	)
	t.check(
		"Meer: Fernkulisse",
		view != null and view.part_names().has("FernMeer"),
		str(view.part_names() if view else [])
	)
	await t.look(Vector2(area.position.x + 220.0, mid.y), 160.0)
	await t.shot("rand_meer")
	bm.call("undo")
	await t.frames(90)
	t.check("Rückgängig: Rand weg", bm.get("map").get("edge").is_empty())
	t.check("Rückgängig: Gelände zurück", absf(field.height_at(edge_x, mid.y) - before) < 0.01)
	await _apply_edge(t, 2, true)
	t.check("Pad: Rand Berge", Spaet.of("MapEdge").kind(bm.get("map").get("edge")) == "berge")
	await t.shot("rand_berge")
	await _apply_edge(t, 1, false)
	t.check("Maus: Rand Dunst", Spaet.of("MapEdge").kind(bm.get("map").get("edge")) == "dunst")
	await t.shot("rand_dunst")
	await _soft_border(t, area)


static func _soft_border(t: Object, area: Rect2) -> void:
	var bm: Node = t.bm
	bm.get("b6").call("request_play")
	await _play(t)
	var drive: Variant = bm.get_parent().get_node("DriveController")
	var guard: MapEdgeGuard = bm.find_child("KartenrandSperre", true, false)
	if drive.car == null or guard == null:
		t.check("Sperre: Auto im Spiel", false)
		await _back(t)
		return
	var p: Variant = drive.car.physics
	p.position = Vector2(area.end.x - 60.0, area.get_center().y)
	p.yaw = PI / 2.0
	p.speed = 25.0
	var warned: Variant = 0.0
	for i: int in 120:
		await t.frames(1)
		warned = maxf(warned, guard.warn)
	t.check("Sperre: Hinweis", warned > 0.5, "%.2f" % warned)
	t.check(
		"Sperre: Auto bleibt auf der Karte",
		p.position.x <= area.end.x + 0.01,
		"x %.1f / %.1f" % [p.position.x, area.end.x]
	)
	p.position = Vector2(area.end.x - 50.0, area.get_center().y)
	p.yaw = PI / 2.0
	p.speed = 15.0
	await t.frames(10)
	await t.shot("sperre")
	await _back(t)


static func here(t: Object) -> void:
	var bm: Node = t.bm
	var map: Variant = bm.get("map")
	var s: Variant = Spaet.of("MapGeometry").nearest_street(map, map.bounds.get_center(), true)
	var on_street: Vector2 = s["pos"]
	await t.look(on_street + Vector2(3.0, 0.0), 140.0)
	await t.key(KEY_B, true)
	t.check("Umschalt+B: Probelauf", await _play(t))
	t.check(
		"Hier: im Auto auf der Straße",
		Spaet.of("BuildPlayer").last_here.get("kind") == Spaet.of("ProbeStart").Kind.CAR,
		str(Spaet.of("BuildPlayer").last_here)
	)
	await t.shot("hier_auto")
	await _back(t)
	var back: Vector2 = bm.get("cam").get("target")
	t.check(
		"Zurück an derselben Kamerastelle",
		back.distance_to(on_street + Vector2(3.0, 0.0)) < 1.0,
		str(back)
	)
	var field: Object = bm.get("terrain").get("field")
	var off: Variant = _off_street(map, field)
	for dx: int in range(-2, 3):
		for dz: int in range(-2, 3):
			var c: Variant = field.cell_of(off.x + dx * field.cell, off.y + dz * field.cell)
			field.water[field.idx(c.x, c.y)] = 1
	await t.look(off, 140.0)
	# The test run rebuilds the terrain from the map, so the water cells set here are checked
	# right away against the live grid.
	var c: Variant = Spaet.of("ProbeStart").checks(map, field, null)
	var dry: Variant = Spaet.of("ProbeStart").choose(off, c["blocked"], c["street"])
	var dry_pos: Vector2 = dry["pos"]
	t.check(
		"Hier: aus dem Wasser verschoben",
		bool(dry["moved"]) and not field.is_water_at(dry_pos.x, dry_pos.y),
		str(dry_pos)
	)
	t.check("Pad: Hier starten im Menü", await t.menu_pad("here") and await _play(t))
	t.check(
		"Hier: zu Fuß",
		Spaet.of("BuildPlayer").last_here.get("kind") == Spaet.of("ProbeStart").Kind.FOOT,
		str(Spaet.of("BuildPlayer").last_here)
	)
	await t.shot("hier_fuss")
	await _back(t)


## A dry point at least 60 m from every street inside the map.
static func _off_street(map: Variant, field: Variant) -> Vector2:
	var area: Variant = field.area().grow(-300.0)
	for i: int in 900:
		var p: Variant = (
			area.position + Vector2(fmod(i * 97.0, area.size.x), fmod(i * 61.0, area.size.y))
		)
		var s: Variant = Spaet.of("MapGeometry").nearest_street(map, p, true)
		if s.is_empty() or (s["pos"] as Vector2).distance_to(p) > 60.0:
			return p
	return area.position


static func publish(t: Object) -> void:
	var dlg: Variant = t.bm.get("maps").get("publish")
	var answers: Variant = {"code": 200}
	dlg.link.transport = func(
		_m: int, url: String, _h: PackedStringArray, _b: String
	) -> Dictionary:
		if url.ends_with("/anmelden"):
			var cookie: Variant = PackedStringArray(["Set-Cookie: npv_sitzung=t1; Path=/"])
			return {
				"code": 200,
				"headers": cookie,
				"body": JSON.stringify({"name": "admin", "csrf": "c"})
			}
		if url.ends_with("/karten"):
			var text: Variant = "Die Karte braucht rand; das kann der laufende Spielserver noch nicht."
			var body: Variant = (
				{"ok": true, "id": "p17_probe"} if answers["code"] == 200 else {"text": text}
			)
			return {
				"code": answers["code"],
				"headers": PackedStringArray(),
				"body": JSON.stringify(body)
			}
		return {"code": 200, "headers": PackedStringArray(), "body": JSON.stringify({"ok": true})}
	t.check("Maus: Veröffentlichen im Menü", await t.menu_mouse("publish") and dlg.visible)
	t.check("Prüfung frei", not bool(dlg.prep.get("blocked", true)), str(dlg.prep.get("text")))
	(_node(dlg, "Inhalt/ZeilePasswort/Passwort") as LineEdit).text = "probe"
	(_node(dlg, "Inhalt/ZeileVerwalter/Verwalter") as LineEdit).text = "admin"
	await t.press(_node(dlg, "Inhalt/BtnZeile/BtnSenden"))
	await t.frames(10)
	t.check("Angenommen", dlg.result.begins_with("Angenommen"), dlg.result)
	await t.shot("veroeffentlichen")
	await t.press(_node(dlg, "Inhalt/BtnZeile/BtnAktiv"))
	t.check("Als aktive Karte gesetzt", dlg.result.begins_with("Als aktive Karte"), dlg.result)
	answers["code"] = 409
	await t.press(_node(dlg, "Inhalt/BtnZeile/BtnSenden"))
	await t.frames(10)
	t.check("Spielserver zu alt", dlg.result.begins_with("Spielserver zu alt"), dlg.result)
	await t.shot("veroeffentlichen_abgelehnt")
	dlg.close()
	var bad: Array[Dictionary] = [
		{"id": "x", "severity": &"fehler", "text": "Probe", "where": Vector2.INF}
	]
	dlg.open(dlg.get("_dir"), dlg.get("_id"), bad)
	await t.frames(10)
	t.check("Fehler sperren", _node(dlg, "Inhalt/BtnZeile/BtnSenden").get("disabled"))
	await t.shot("veroeffentlichen_gesperrt")
	t.check(
		"Pad: Zur Fundliste", await t.pad_press(dlg, _node(dlg, "Inhalt/BtnZeile/BtnFundliste"))
	)
	await t.frames(30)
	t.check("Fundliste offen", t.bm.get("b6").get("panel").visible)
	await t.joy(JOY_BUTTON_B)
	answers["code"] = 0
	t.check("Pad: Veröffentlichen im Menü", await t.menu_pad("publish") and dlg.visible)
	(_node(dlg, "Inhalt/ZeilePasswort/Passwort") as LineEdit).text = "probe"
	dlg.link.transport = func(_m: int, _u: String, _h: PackedStringArray, _b: String) -> Dictionary:
		return {"code": 0, "headers": PackedStringArray(), "body": ""}
	t.check("Pad: Senden", await t.pad_press(dlg, _node(dlg, "Inhalt/BtnZeile/BtnSenden")))
	await t.frames(10)
	t.check("Ohne Server: Datei bleibt", dlg.result.contains("als Datei bereit"), dlg.result)
	await t.shot("veroeffentlichen_ohne_server")
	dlg.close()
