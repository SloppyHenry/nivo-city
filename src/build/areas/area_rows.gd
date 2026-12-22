class_name AreaRows
extends RefCounted
## Contents of the zone, place and start bars ([AreaBar]) and of the properties panel for the
## selection: one list of buttons per row, built from the tool state of [BuildAreas].

const STEP_DENSITY := 0.1


static func zone(a: BuildAreas) -> void:
	var t := a.zones
	var top: Array = []
	for i: int in ZoneTool.MODE_NAMES.size():
		top.append(
			["Modus%d" % i, ZoneTool.MODE_NAMES[i], t.mode == i, a.act_bar.zone_mode.bind(i)]
		)
	top.append(["ArtNeu", "Art: %s" % MapZones.LABELS[t.kind], false, a.act_bar.cycle_new_kind])
	if t.mode == ZoneTool.Mode.PINSEL:
		var step := func(d: int) -> void: a.act_bar.nudge_brush(5.0 * d)
		top.append(_value("Radius", "%d m" % roundi(t.brush), step))
	top.append_array(_draft(a, t.draft))
	var z := t.selected()
	var sel: Array = []
	if not z.is_empty():
		var r := MapZones.fill_rules(z)
		sel = [
			[
				"Art",
				"Art ▸ %s" % MapZones.LABELS.get(str(z["art"]), ""),
				false,
				a.act_bar.zone_cycle_kind
			],
			["Stil", "Stil ▸ %s" % _style(z), false, a.act_bar.zone_cycle_style],
			_value(
				"Von", "%d Gesch." % r["min"], func(d: int) -> void: a.act_bar.zone_floors(0, d)
			),
			_value(
				"Bis", "%d Gesch." % r["max"], func(d: int) -> void: a.act_bar.zone_floors(1, d)
			),
			_value(
				"Dichte",
				"%d %%" % roundi(float(r["density"]) * 100.0),
				func(d: int) -> void: a.act_bar.zone_density(STEP_DENSITY * d)
			),
			["NameFeld", "Name", false, a.focus_name],
		]
		if t.corner >= 0:
			sel.append(["PunktWeg", "Punkt löschen (Entf)", false, a.delete])
	a.zone_bar.show_rows(top, sel, z.get("name") if not z.is_empty() else null, a.status)


static func place(a: BuildAreas) -> void:
	var t := a.places
	var top: Array = []
	for k: String in MapPlaces.KINDS:
		top.append(["Art_" + k, MapPlaces.LABELS[k], t.kind == k, a.act_bar.place_kind.bind(k)])
	top.append_array(_draft(a, t.draft))
	var p := t.selected()
	var sel: Array = []
	if not p.is_empty():
		sel.append(["Gewaehlt", MapPlaces.LABELS.get(str(p["art"]), ""), false, Callable()])
		if p.has("richtung"):
			sel.append(["Drehen", "Drehen", false, a.act_bar.place_turn, &"rotate"])
		sel.append(["NameFeld", "Name", false, a.focus_name])
	a.place_bar.show_rows(top, sel, p.get("name") if not p.is_empty() else null, a.status)


static func start(a: BuildAreas) -> void:
	var t := a.starts
	var top: Array = [
		["Hauptstart", "Hauptstart setzen", not t.add_mode, a.act_bar.start_add.bind(false)],
		["WeitererStart", "Weiterer Start", t.add_mode, a.act_bar.start_add.bind(true)],
		["ModusNeu", "Neu: %s" % MapStarts.MODE_LABELS[t.mode], false, a.act_bar.start_new_mode],
		["Anzahl", "%d Start(s)" % MapStarts.all(a.map).size(), false, Callable()],
	]
	var s := t.selected()
	var sel: Array = []
	if not s.is_empty():
		var what := "Hauptstart" if bool(s["haupt"]) else "Start %d" % (t.sel + 1)
		sel.append(["Gewaehlt", what, false, Callable()])
		if not bool(s["haupt"]):
			sel.append(["ZumHauptstart", "Zum Hauptstart", false, a.act_bar.start_main])
		sel.append(
			["Modus", "Modus ▸ %s" % MapStarts.MODE_LABELS[s["modus"]], false, a.act_bar.start_mode]
		)
		sel.append(["Drehen", "Drehen", false, a.act_bar.start_turn, &"rotate"])
		sel.append(["NameFeld", "Name", false, a.focus_name])
	a.start_bar.show_rows(top, sel, s.get("name") if not s.is_empty() else null, a.status)


static func _draft(a: BuildAreas, draft: PackedVector2Array) -> Array:
	if draft.is_empty():
		return []
	return [
		["Fertig", "Fertig", false, a.finish, &"check"],
		["Zurück", "Zurück", false, a.back, &"undo"],
	]


## Value with − and + for [method AreaBar.show_rows].
static func _value(title: String, text: String, on_step: Callable) -> Array:
	return [title, title, text, on_step, AreaBar.VALUE]


static func _style(z: Dictionary) -> String:
	var s := str(z.get("stil", ""))
	if not s.is_empty():
		return BuildingCatalog.area_label(s)
	var d := str(MapZones.DEFAULT_STYLE.get(str(z.get("art", "")), ""))
	return "auto" if d.is_empty() else "auto (%s)" % BuildingCatalog.area_label(d)


## Properties panel rows for the selection: [[key, value], ...]; empty without selection.
static func props(a: BuildAreas) -> Array:
	match a.tool:
		&"zones":
			var z := a.zones.selected()
			if z.is_empty():
				return []
			var r := MapZones.fill_rules(z)
			return [
				["Art", MapZones.LABELS.get(str(z["art"]), "")],
				["Name", str(z.get("name", "")) if not str(z.get("name", "")).is_empty() else "–"],
				["Stil", _style(z)],
				["Geschosse", "%d–%d" % [r["min"], r["max"]]],
				["Dichte", "%d %%" % roundi(float(r["density"]) * 100.0)],
				["Punkte", str((z["punkte"] as Array).size())],
			]
		&"places":
			var p := a.places.selected()
			if p.is_empty():
				return []
			return [
				["Art", MapPlaces.LABELS.get(str(p["art"]), "")], ["Name", str(p.get("name", ""))]
			]
		&"start":
			var s := a.starts.selected()
			if s.is_empty():
				return []
			return [
				["Modus", MapStarts.MODE_LABELS[s["modus"]]],
				["Blick", "%d°" % roundi(float(s["rot"]))]
			]
	return []
