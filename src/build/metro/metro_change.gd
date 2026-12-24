class_name MetroChange
extends RefCounted
## What the keys and finished pointer actions of the subway tool change: each is one undo step.

const LENGTH_STEP := 16.0
const DEPTH_STEP := 0.5


static func on_done(t: BuildMetro, label: String) -> void:
	t.wake()
	var known := t.session.halls().map(func(h: Dictionary) -> int: return int(h["id"]))
	t.session.native.call(&"stored")
	var s: PackedFloat64Array = t.session.native.call(&"refresh")["stations"]
	for i: int in range(0, s.size(), 6):
		if not known.has(int(s[i])):
			name_hall(t, int(s[i]), Vector2(s[i + 1], s[i + 2]))
	t.store(label)
	for i: int in range(0, s.size(), 6):
		if not known.has(int(s[i])):
			t.view.pop.call_deferred(int(s[i]))


static func name_hall(t: BuildMetro, id: int, at: Vector2) -> void:
	var taken: Array[String] = []
	taken.assign(t.session.halls().map(func(h: Dictionary) -> String: return str(h["name"])))
	var name := MetroNames.suggest(t.m.map, at, taken)
	if not name.is_empty():
		t.session.native.call(&"hall_set", id, name, "fliesen")


static func delete(t: BuildMetro) -> bool:
	if (
		t.hand.dragging
		or t.hand.is_drawing()
		or t.hand.hot.is_empty()
		or t.mode > BuildMetro.Mode.STRECKE
	):
		return false
	var at: Vector2 = t.hand.state["pos"]
	t.session.native.call(&"delete", t.hand.hot)
	t.hand.hot.clear()
	t.hand.pulse(at, 8.0, true)
	t.store("U-Bahn löschen")
	return true


static func smooth(t: BuildMetro) -> bool:
	if t.mode != BuildMetro.Mode.STRECKE or t.hand.track() == 0 or t.hand.is_drawing():
		return false
	var ok: bool = t.session.native.call(&"smooth", t.hand.track())
	t.say("Strecke geglättet" if ok and t.store("Glätten") else "Glatter geht es hier nicht")
	return true


static func turn(t: BuildMetro, by: float) -> bool:
	if t.mode != BuildMetro.Mode.BAHNHOF or t.hand.dragging:
		return false
	if t.hand.is_over(MetroHand.STATION):
		reshape(t, int(t.hand.hot[1]), 0, by)
	else:
		t.hand.turn = wrapf(t.hand.turn + by, -PI, PI)
	return true


static func size(t: BuildMetro, by: int) -> bool:
	if t.hand.dragging or t.hand.is_drawing() or t.mode > BuildMetro.Mode.STRECKE:
		return false
	if t.mode == BuildMetro.Mode.STRECKE:
		return sink(t, t.hand.hot, by * DEPTH_STEP)
	if t.hand.is_over(MetroHand.STATION):
		reshape(t, int(t.hand.hot[1]), by, 0.0)
	else:
		t.bar.length.nudge(by)
	return true


## Makes station [param id] [param steps] modules longer or turns it by [param by].
static func reshape(t: BuildMetro, id: int, steps: int, by: float) -> void:
	var length := clampf(MetroProps.length_of(t, id) + steps * LENGTH_STEP, 32.0, 64.0)
	if t.session.native.call(&"reshape", id, length, by):
		t.store("Bahnhof ändern")
	else:
		t.say("Dafür ist hier kein Platz", true)


static func sink(t: BuildMetro, what: PackedFloat64Array, by: float) -> bool:
	if what.is_empty() or int(what[0]) == MetroHand.STATION:
		t.say("Dafür auf eine Strecke zeigen", true)
		return true
	var y: float = t.session.native.call(&"sink", what, by)
	if is_nan(y):
		t.say("Tiefer oder höher geht es hier nicht", true)
	elif t.store("Tiefe"):
		t.say(MetroText.depth(y, t.session.native.call(&"surface", t.hand.state["pos"])))
	return true


## The long section changes the depth while the button is held; the step ends with it.
static func on_sunk(t: BuildMetro, s: float, by: float) -> void:
	var what: PackedFloat64Array = t.session.native.call(&"place_at", t.hand.track(), s)
	if not what.is_empty():
		t.session.native.call(&"sink", what, by)
	t.wake()


static func connect_bar(t: BuildMetro) -> void:
	var bar := t.bar
	bar.mode_picked.connect(t.set_mode)
	bar.pressed.connect(func(what: StringName) -> void: button(t, what))
	bar.length_changed.connect(func(v: float) -> void: t.hand.length = v)
	bar.depth_stepped.connect(func(d: int) -> void: t.act(&"size", d))
	bar.line_picked.connect(t.pick_line)
	bar.section.chosen.connect(t.m.cam.fly_to)
	bar.section.sunk.connect(func(s: float, by: float) -> void: on_sunk(t, s, by))
	bar.section.settled.connect(on_done.bind(t, "Tiefe"))


## Buttons of [MetroBar].
static func button(t: BuildMetro, what: StringName) -> void:
	match what:
		&"finish", &"back":
			t.act(what)
		&"smooth":
			t.act(&"reroll")
		&"turn":
			t.act(&"turn")
		&"line_new":
			t.line = -1
			t.show_lines()
			t.say("Neue Linie: auf einen Bahnhof klicken")
		&"finding":
			MetroShow.next_finding(t)
		&"fix":
			if t.session.native.call(&"mend", t.finding) and t.store("Beheben"):
				t.say("Behoben")
		&"ride":
			t.start_ride(t.m.cam.target)
