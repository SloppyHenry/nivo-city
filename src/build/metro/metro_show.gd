class_name MetroShow
extends RefCounted
## Brings the picture, the marks and the texts of the subway tool up to date.

const FIRST := "Auf eine breite Straße klicken, um den ersten Bahnhof zu setzen."


static func show(t: BuildMetro) -> void:
	var state := t.hand.state
	var idle := not t.active or t.mode > BuildMetro.Mode.STRECKE or t.hand.is_idle()
	t.view.height = t.m.cam.height
	t.view.update(state, idle, verdict(t))
	var marks := t.view.marks
	var points: PackedFloat64Array = state["points"]
	var hot := Vector2i(-1, -1)
	if t.hand.is_over(MetroHand.POINT):
		hot = Vector2i(int(t.hand.hot[1]), int(t.hand.hot[2]))
	var shown := points if t.active and t.mode == BuildMetro.Mode.STRECKE else PackedFloat64Array()
	var surface := func(p: Vector2) -> float: return t.session.native.call(&"surface", p)
	marks.show_points(shown, hot, t.m.cam.height, surface)
	t.places = t.session.native.call(&"places", false)
	var color := t.session.color_of(0)
	marks.show_exits(t.places, t.active and t.mode == BuildMetro.Mode.AUFGAENGE, t.hot_exit, color)
	marks.show_names(state["stations"], func(id: int) -> String: return name_of(t, id))
	var spot: Variant = t.hand.trouble.get("spot")
	marks.show_spot(spot, 0.0 if spot == null else float(surface.call(spot)))
	if t.active:
		show_texts(t)


static func show_texts(t: BuildMetro) -> void:
	var note := t.note if t.note_left > 0.0 else ""
	t.bar.set_status(status(t))
	var text := note
	if note.is_empty() and t.mode <= BuildMetro.Mode.STRECKE:
		text = MetroText.figures(t.hand.state, t.hand.trouble)
	elif note.is_empty():
		text = MetroPoints.mark_text(t)
	if text.is_empty():
		t.m.houses.label.visible = false
	else:
		var bad := t.note_bad
		if note.is_empty():
			bad = (
				t.mode <= BuildMetro.Mode.STRECKE and MetroText.is_bad(t.hand.state, t.hand.trouble)
			)
		t.m.houses.label.show_at(t.hand.screen, text, not bad)
	if t.mode == BuildMetro.Mode.STRECKE:
		t.bar.section.show_track(t.session.native.call(&"section", t.hand.track()))
		t.bar.section.point_at(t.hand.hot[3] if t.hand.is_over(MetroHand.TRACK) else NAN)


## Second row of the bar: the finding shown last or the hint for the first station.
static func status(t: BuildMetro) -> String:
	if t.finding >= 0 and t.finding < t.session.findings.size():
		var f := t.session.findings[t.finding]
		return "%s %s" % [f["text"], f["advice"]]
	var first := t.mode == BuildMetro.Mode.BAHNHOF and t.session.halls().is_empty()
	return FIRST if first else ""


static func verdict(t: BuildMetro) -> Color:
	if bool(t.hand.state["blocked"]) or bool(t.hand.trouble.get("error", false)):
		return NeonPalette.SIGNAL_RED
	return NeonPalette.NEON_GREEN if t.hand.trouble.is_empty() else NeonPalette.NEON_YELLOW


static func name_of(t: BuildMetro, id: int) -> String:
	var hall := t.session.hall(id)
	if hall.is_empty():
		return ""
	var out := str(hall["name"])
	if t.mode != BuildMetro.Mode.LINIE:
		return out
	for l: Dictionary in t.session.lines():
		if MetroSession.stops_at(l, id):
			out += " · " + str(l["name"])
	return out


static func next_finding(t: BuildMetro) -> void:
	if t.session.findings.is_empty():
		return
	t.finding = (t.finding + 1) % t.session.findings.size()
	var f := t.session.findings[t.finding]
	t.m.cam.fly_to(f["where"] as Vector2)
	t.bar.show_findings(t.session.findings, t.finding)
	t.wake()
