class_name MetroPoints
extends RefCounted
## The modes "Aufgänge" and "Linie" of the subway tool: they only touch what is there. A click
## opens or closes stairs, or takes a station into the chosen line and out of it.


## Exit or station under the pointer in the modes that only touch what is there.
static func find_mark(t: BuildMetro) -> void:
	var at: Variant = t.hand.ground()
	t.hot_exit = -1
	t.hand.hot.clear()
	if at == null:
		return
	if t.mode == BuildMetro.Mode.AUFGAENGE:
		t.hot_exit = MetroMarks.exit_at(t.places, at as Vector2)
	if t.hot_exit < 0:
		t.hand.find_hall(at as Vector2)


static func mark_text(t: BuildMetro) -> String:
	if t.hot_exit >= 0:
		var j := t.hot_exit * MetroMarks.PLACE
		var letter := MetroMarks.LETTERS[int(t.places[j + 1])]
		var why := MetroMarks.REASONS[int(t.places[j + 6])]
		if t.places[j + 7] > 0.5:
			return "Aufgang %s schließen" % letter
		return "Aufgang %s %s" % [letter, "öffnen" if why.is_empty() else "liegt " + why]
	if not t.hand.is_over(MetroHand.STATION):
		var new_line := t.line < 0 and t.mode == BuildMetro.Mode.LINIE
		return "Neue Linie: auf einen Bahnhof klicken" if new_line else ""
	var hall := t.session.hall(int(t.hand.hot[1]))
	if hall.is_empty() or t.mode == BuildMetro.Mode.AUFGAENGE:
		return str(hall.get("name", ""))
	var own := t.session.line(t.line)
	if own.is_empty():
		return "%s: neue Linie beginnen" % hall["name"]
	var word := "aus" if MetroSession.stops_at(own, int(t.hand.hot[1])) else "in"
	return "%s %s %s nehmen" % [hall["name"], word, own["name"]]


static func press_mark(t: BuildMetro) -> void:
	t.places = t.session.native.call(&"places", false)
	find_mark(t)
	if t.hot_exit >= 0:
		press_exit(t)
	elif t.hand.is_over(MetroHand.STATION):
		var id := int(t.hand.hot[1])
		if t.mode == BuildMetro.Mode.LINIE:
			press_stop(t, id)
		else:
			t.select(id)


static func press_exit(t: BuildMetro) -> void:
	var j := t.hot_exit * MetroMarks.PLACE
	var why := MetroMarks.REASONS[int(t.places[j + 6])]
	if not why.is_empty() and t.places[j + 7] < 0.5:
		t.say("Hier geht kein Aufgang: liegt %s" % why, true)
		return
	t.session.native.call(&"exit_toggle", int(t.places[j]), int(t.places[j + 1]))
	t.hand.pulse(Vector2(t.places[j + 2], t.places[j + 4]), 5.0)
	t.store("Aufgang")


static func press_stop(t: BuildMetro, id: int) -> void:
	if t.session.line(t.line).is_empty():
		t.line = int(t.session.native.call(&"line_new", id))
		if t.line == 0:
			t.say("Mehr Linien gehen nicht", true)
			return
		t.store("Neue Linie")
		t.pick_line(t.line)
		t.say("Jetzt die nächsten Bahnhöfe anklicken")
		return
	if not t.session.native.call(&"line_stop", t.line, id):
		t.say("Der letzte Bahnhof bleibt. Die ganze Linie rechts löschen.", true)
		return
	var s: Dictionary = t.session.hall(id)
	t.hand.pulse(Vector2(float(s["x"]), float(s["z"])), 9.0)
	t.store("Linie ändern")
