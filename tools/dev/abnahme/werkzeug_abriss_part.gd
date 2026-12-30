extends RefCounted
## Part `abriss` of werkzeug_eingabe_test.gd: the one demolish tool (rail or key X) removes a
## house, a street, plants, a river, a stop, a start, a place and a zone; each comes back
## with one undo.


static func run(t: Object) -> void:
	var c: Vector2 = t.spot
	await _build(t, c)
	await t.key(KEY_X)
	t.check("X wählt Abreißen", t.tool() == "demolish", t.tool())
	await t.key(KEY_1, true)  # the tool keeps the mode last used
	var m: Object = t.map
	var waters := func() -> int: return t.bm.terrain.field.waters.rivers.size()
	await _gone(t, "Alles: Haus", _house_at(t), func() -> int: return m.buildings_placed.size())
	await _gone(t, "Alles: Haltepunkt", _stop_at(t), func() -> int: return m.stops.size())
	await _gone(t, "Alles: Pflanze", _plant_at(t), func() -> int: return m.greenery_objects.size())
	await _gone(t, "Alles: Straße", c + Vector2(0, 0), func() -> int: return m.segments.size())
	await _gone(t, "Alles: Start", c + Vector2(-32, 0), func() -> int: return m.starts.size())
	await _gone(t, "Alles: Ort", c + Vector2(0, 70), func() -> int: return m.places.size())
	await _gone(t, "Alles: Fluss", c + Vector2(0, -80), waters)
	await _modes(t, c)
	await t.key(KEY_ESCAPE)
	t.check("Abreißen: Esc zurück", t.tool() == "select", t.tool())
	for id: String in ["street", "house", "green", "water", "zones", "places", "start", "stop"]:
		await t.choose(id)
		var own: Array = t.dock.context.find_children("*", "Button", true, false).filter(
			func(b: Button) -> bool:
				var text := (b.text + b.tooltip_text + str(b.name)).to_lower()
				return b.is_visible_in_tree() and ("entfernen" in text or "abreiß" in text)
		)
		t.check("%s: kein eigener Abriss-Knopf" % id, own.is_empty(), own)


static func _build(t: Object, c: Vector2) -> void:
	await t.choose("street")
	await t.click(c + Vector2(-40, 0))
	await t.click(c + Vector2(40, 0))
	await t.key(KEY_ENTER)
	await t.idle()
	await t.choose("house")
	await t.click(c + Vector2(0, 22))
	await t.idle()
	await t.choose("green")
	await t.key(KEY_1, true)
	await t.click(c + Vector2(0, -45))
	await t.choose("water")
	for x: int in [-50, 0, 50]:
		await t.click(c + Vector2(x, -80))
	await t.key(KEY_ENTER)
	await t.idle()
	await t.choose("stop")
	await t.click(c + Vector2(20, 5))
	await t.choose("start")
	await t.key(KEY_2, true)
	await t.click(c + Vector2(-32, 8))
	await t.choose("places")
	await t.click(c + Vector2(0, 70))
	await t.choose("zones")
	for d: Vector2 in [Vector2(-14, -14), Vector2(14, -14), Vector2(14, 14)]:
		await t.click(c + Vector2(70, 60) + d)
	await t.key(KEY_ENTER)


## One click at [param at] takes exactly one, one undo brings it back.
static func _gone(t: Object, name: String, at: Vector2, count: Callable) -> void:
	var n0: int = count.call()
	await t.click(at)
	await t.idle()
	t.check(name + " weg", count.call() == n0 - 1, "%d -> %d" % [n0, count.call()])
	if name.ends_with("Haus"):
		await t.shot("abriss")
	await t.undo()
	t.check(name + " Strg+Z", count.call() == n0, count.call())


static func _modes(t: Object, c: Vector2) -> void:
	var m: Object = t.map
	await t.key(KEY_3, true)
	var n0: int = m.buildings_placed.size()
	await t.click(_house_at(t))
	t.check("Nur Straßen: Haus bleibt", m.buildings_placed.size() == n0)
	await t.key(KEY_4, true)
	var r: float = t.input.demolish.radius.value
	await t.key(KEY_PLUS)
	t.check("Nur Grün: + vergrößert", t.input.demolish.radius.value > r)
	await t.shot("abriss_gruen")
	n0 = m.greenery_objects.size()
	await t.click(_plant_at(t) + Vector2(6, 0))
	t.check("Nur Grün: Kreis räumt", m.greenery_objects.size() < n0)
	await t.undo()
	t.check("Nur Grün: Strg+Z", m.greenery_objects.size() == n0)
	await t.key(KEY_6, true)
	await _gone(t, "Marken: Zone", c + Vector2(74, 56), func() -> int: return m.zones.size())


static func _house_at(t: Object) -> Vector2:
	var d: Dictionary = t.map.buildings_placed[-1]
	return Vector2(float(d["x"]), float(d["z"]))


static func _plant_at(t: Object) -> Vector2:
	var d: Dictionary = t.map.greenery_objects[-1]
	return Vector2(float(d["x"]), float(d["z"]))


static func _stop_at(t: Object) -> Vector2:
	var p: Vector3 = StopTool._post_spot(t.map.stops[-1])
	return Vector2(p.x, p.z)
