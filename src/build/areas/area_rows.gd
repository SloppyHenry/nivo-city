class_name AreaRows
extends RefCounted
## Contents of the zone, place and start bars ([AreaBar]) and of the properties panel for the
## selection: one list of buttons per row, built from the tool state of [BuildAreas].

const STEP_DENSITY := 0.1


static func zone(a: BuildAreas) -> void:
	var t := a.zones
	var top: Array = []
	for i: int in ZoneTool.MODE_NAMES.size():
		top.append(["Modus%d" % i, ZoneTool.MODE_NAMES[i], t.mode == i, a.act.zone_mode.bind(i)])
	top.append(["ArtNeu", "Art: %s" % MapZones.LABELS[t.kind], false, a.act.cycle_new_kind])
	if t.mode == ZoneTool.Mode.PINSEL:
		top.append(["PinselKleiner", "Pinsel −", false, a.act.nudge_brush.bind(-5.0)])
		top.append(["Pinselgroesse", "%d m" % roundi(t.brush), false, Callable()])
		top.append(["PinselGroesser", "Pinsel +", false, a.act.nudge_brush.bind(5.0)])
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
				a.act.zone_cycle_kind
			],
			["Stil", "Stil ▸ %s" % _style(z), false, a.act.zone_cycle_style],
			["MinWeniger", "min −", false, a.act.zone_floors.bind(0, -1)],
			["Geschosse", "%d–%d Gesch." % [r["min"], r["max"]], false, Callable()],
			["MinMehr", "min +", false, a.act.zone_floors.bind(0, 1)],
			["MaxWeniger", "max −", false, a.act.zone_floors.bind(1, -1)],
			["MaxMehr", "max +", false, a.act.zone_floors.bind(1, 1)],
			["DichteWeniger", "Dichte −", false, a.act.zone_density.bind(-STEP_DENSITY)],
			["Dichte", "%d %%" % roundi(float(r["density"]) * 100.0), false, Callable()],
			["DichteMehr", "Dichte +", false, a.act.zone_density.bind(STEP_DENSITY)],
			["NameFeld", "Name", false, a.focus_name],
			["Loeschen", "Punkt löschen" if t.corner >= 0 else "Zone löschen", false, a.delete],
		]
	a.zone_bar.show_rows(top, sel, z.get("name") if not z.is_empty() else null, a.status)


static func place(a: BuildAreas) -> void:
	var t := a.places
	var top: Array = []
	for k: String in MapPlaces.KINDS:
		top.append(["Art_" + k, MapPlaces.LABELS[k], t.kind == k, a.act.place_kind.bind(k)])
	top.append_array(_draft(a, t.draft))
	var p := t.selected()
	var sel: Array = []
	if not p.is_empty():
		sel.append(["Gewaehlt", MapPlaces.LABELS.get(str(p["art"]), ""), false, Callable()])
		if p.has("richtung"):
			sel.append(["Richtung", "Richtung +45°", false, a.act.place_turn])
		sel.append(["NameFeld", "Name", false, a.focus_name])
		sel.append(["Loeschen", "Löschen", false, a.delete])
	a.place_bar.show_rows(top, sel, p.get("name") if not p.is_empty() else null, a.status)


static func start(a: BuildAreas) -> void:
	var t := a.starts
	var top: Array = [
		["Hauptstart", "Hauptstart setzen", not t.add_mode, a.act.start_add.bind(false)],
		["WeitererStart", "Weiterer Start", t.add_mode, a.act.start_add.bind(true)],
		["ModusNeu", "Neu: %s" % MapStarts.MODE_LABELS[t.mode], false, a.act.start_new_mode],
		["Anzahl", "%d Start(s)" % MapStarts.all(a.map).size(), false, Callable()],
	]
	var s := t.selected()
	var sel: Array = []
	if not s.is_empty():
		var what := "Hauptstart" if bool(s["haupt"]) else "Start %d" % (t.sel + 1)
		sel.append(["Gewaehlt", what, false, Callable()])
		if not bool(s["haupt"]):
			sel.append(["ZumHauptstart", "Zum Hauptstart", false, a.act.start_main])
		sel.append(
			["Modus", "Modus ▸ %s" % MapStarts.MODE_LABELS[s["modus"]], false, a.act.start_mode]
		)
		sel.append(["Drehen", "Blick +45°", false, a.act.start_turn])
		sel.append(["NameFeld", "Name", false, a.focus_name])
		sel.append(["Loeschen", "Löschen", false, a.delete])
	a.start_bar.show_rows(top, sel, s.get("name") if not s.is_empty() else null, a.status)


static func _draft(a: BuildAreas, draft: PackedVector2Array) -> Array:
	if draft.is_empty():
		return []
	return [
		["Fertig", "Fertig (%d)" % draft.size(), false, a.finish],
		["Zurueck", "Punkt zurück", false, a.back],
	]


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
