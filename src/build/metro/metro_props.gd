class_name MetroProps
extends RefCounted
## Properties of the chosen station or line in the panel on the right.

const WALLS := {"fliesen": "Fliesen", "beton": "Beton", "glas": "Glas"}
const MODULE := 16.0
const NAME_MAX := 40

## Shown station and line; 0 = none.
var hall := 0
var line := 0


func show_hall(t: BuildMetro, id: int) -> void:
	var h := t.session.hall(id)
	hall = id if not h.is_empty() else 0
	line = 0
	if hall == 0:
		return
	var names: Array[String] = []
	for l: Dictionary in t.session.lines():
		if MetroSession.stops_at(l, id):
			names.append(str(l["name"]))
	var letters: Array = (h["aufgaenge"] as Array).map(
		func(e: Dictionary) -> String: return str(e["platz"]).to_upper()
	)
	var ground: float = t.session.native.call(&"surface", Vector2(float(h["x"]), float(h["z"])))
	var rows := [
		["Länge", "%d m" % roundi(length_of(t, id))],
		["Gleis", MetroText.depth(float(h["y"]), ground)],
		["Aufgänge", ", ".join(letters) if not letters.is_empty() else "keine"],
		["Linien", ", ".join(names) if not names.is_empty() else "keine"],
	]
	var next_wall := func() -> void: _next_wall(t, id)
	var actions := [
		["Länger", MetroChange.reshape.bind(t, id, 1, 0.0)],
		["Kürzer", MetroChange.reshape.bind(t, id, -1, 0.0)],
		["Wand: %s" % WALLS.get(str(h["wand"]), h["wand"]), next_wall],
		["Aufgänge automatisch", func() -> void: _auto(t, id)],
		["Testfahrt", func() -> void: t.start_ride(Vector2(float(h["x"]), float(h["z"])))],
		["Löschen", func() -> void: _delete_hall(t, id)],
	]
	var save := func(text: String) -> void: _rename_hall(t, id, text)
	t.m.dock.props.open("Bahnhof", rows, actions, _name_field(str(h["name"]), save))


func show_line(t: BuildMetro, id: int) -> void:
	var l := t.session.line(id)
	line = id if not l.is_empty() else 0
	hall = 0
	if line == 0:
		return
	var stops: Array = l["halte"]
	var rows := [
		["Bahnhöfe", str(stops.size())],
		["Takt", MetroText.headway(float(l["takt"]))],
		["Wagen je Zug", str(int(l["wagen"]))],
		["Zug", MetroText.train(str(l["zug"]))],
	]
	var actions := [
		["Öfter", func() -> void: _run(t, id, -1, 0)],
		["Seltener", func() -> void: _run(t, id, 1, 0)],
		["Wagen +", func() -> void: _run(t, id, 0, 1)],
		["Wagen −", func() -> void: _run(t, id, 0, -1)],
		["Anderer Zug", func() -> void: _change_train(t, id, str(l["zug"]))],
		["Linie löschen", func() -> void: _delete_line(t, id)],
	]
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	var save := func(text: String) -> void: _look(t, id, text, str(l["farbe"]))
	box.add_child(_name_field(str(l["name"]), save))
	var paint := func(html: String) -> void: _look(t, id, str(l["name"]), html)
	box.add_child(_swatches(str(l["farbe"]), paint))
	t.m.dock.props.open("Linie", rows, actions, box)


## The subway changed: shows the chosen one anew, or closes the panel if it is gone.
func refresh(t: BuildMetro) -> void:
	if not t.active or not t.m.dock.props.visible:
		return
	var was := hall + line
	if hall > 0:
		show_hall(t, hall)
	elif line > 0:
		show_line(t, line)
	if was > 0 and hall + line == 0:
		t.m.dock.props.close()


static func length_of(t: BuildMetro, id: int) -> float:
	return float(t.session.hall(id).get("module", 4)) * MODULE


static func _name_field(text: String, save: Callable) -> LineEdit:
	var out := LineEdit.new()
	out.name = "Name"
	out.text = text
	out.max_length = NAME_MAX
	out.custom_minimum_size = Vector2(70.0, 12.0)
	out.add_theme_font_size_override("font_size", NeonMenuStyle.SIZE_SMALL)
	var done := func(now: String) -> void:
		if not now.strip_edges().is_empty() and now.strip_edges() != text:
			save.call(now.strip_edges())
	out.text_submitted.connect(done)
	out.focus_exited.connect(func() -> void: done.call(out.text))
	return out


static func _swatches(chosen: String, paint: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	for c: Color in NeonPalette.NEON_COLORS:
		var html := c.to_html(false)
		var b := Button.new()
		b.name = "Farbe_" + html
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(12.0, 12.0)
		var edge := NeonPalette.MOON if html == chosen else Color(NeonPalette.MOON, 0.0)
		for state: String in ["normal", "hover", "pressed"]:
			var box := StyleBoxFlat.new()
			box.bg_color = c
			box.border_color = edge if state == "normal" else NeonPalette.MOON
			box.set_border_width_all(1)
			box.set_corner_radius_all(3)
			b.add_theme_stylebox_override(state, box)
		b.pressed.connect(paint.bind(html))
		row.add_child(b)
	return row


static func _rename_hall(t: BuildMetro, id: int, text: String) -> void:
	t.session.native.call(&"hall_set", id, text, str(t.session.hall(id).get("wand", "fliesen")))
	t.store("Bahnhof umbenennen")


static func _next_wall(t: BuildMetro, id: int) -> void:
	var h := t.session.hall(id)
	var keys := WALLS.keys()
	var next: String = keys[(keys.find(str(h["wand"])) + 1) % keys.size()]
	t.session.native.call(&"hall_set", id, str(h["name"]), next)
	t.store("Wand")


static func _auto(t: BuildMetro, id: int) -> void:
	t.session.native.call(&"exits_auto", id)
	if not t.store("Aufgänge automatisch"):
		t.say("Alle freien Aufgänge sind schon offen")


static func _delete_hall(t: BuildMetro, id: int) -> void:
	t.remove(PackedFloat64Array([MetroHand.STATION, id, 0, 0]))


static func _run(t: BuildMetro, id: int, headway: int, cars: int) -> void:
	t.session.native.call(&"line_run", id, headway, cars)
	if not t.store("Linie ändern"):
		t.say("Mehr geht hier nicht", true)


## The next kind of trains for line [param id].
static func _change_train(t: BuildMetro, id: int, now: String) -> void:
	var next := (MetroStock.KINDS.find(MetroStock.kind_of(now)) + 1) % MetroStock.KINDS.size()
	t.session.native.call(&"line_train", id, MetroStock.KINDS[next])
	t.store("Linie ändern")


static func _look(t: BuildMetro, id: int, text: String, html: String) -> void:
	t.session.native.call(&"line_look", id, text, html)
	t.store("Linie ändern")


static func _delete_line(t: BuildMetro, id: int) -> void:
	t.session.native.call(&"line_remove", id)
	t.store("Linie löschen")
