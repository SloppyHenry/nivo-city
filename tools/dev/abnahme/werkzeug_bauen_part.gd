extends RefCounted
## Part `bauen` of werkzeug_eingabe_test.gd: every building tool with mouse and keyboard.


static func run(t: Object) -> void:
	await _streets(t)
	await _houses(t)
	await _green(t)
	await _terrain(t)
	await _water(t)
	await _areas(t)
	await _stops(t)


## Esc twice: first the drawing ends, then the tool.
static func _esc(t: Object, name: String, drawing: Callable) -> void:
	t.check(name + ": zeichnet", drawing.call())
	var before: String = t.tool()
	await t.key(KEY_ESCAPE)
	t.check(name + ": Esc bricht ab, Werkzeug bleibt", not drawing.call() and t.tool() == before)
	await t.key(KEY_ESCAPE)
	t.check(name + ": Esc zurück zu Auswählen", t.tool() == "select", t.tool())


static func _streets(t: Object) -> void:
	var c: Vector2 = t.spot
	var tool: Object = t.bm.roads.tool
	var drawing := func() -> bool: return tool.is_drawing()
	await t.choose("street")
	var n0: int = t.map.segments.size()
	await t.click(c + Vector2(-40, 0))
	await t.click(c + Vector2(40, 0))
	await t.idle()
	t.check("Straße: zwei Klicks bauen", t.map.segments.size() == n0 + 1)
	t.check("Straße: Knopf Fertig da", t.bar_button("Fertig") != null)
	await t.shot("strasse")
	await t.key(KEY_ENTER)
	t.check("Straße: Enter beendet", not tool.is_drawing())
	await t.click(c + Vector2(-40, 40))
	await t.press(t.bar_button("Zurück"))
	t.check("Straße: Zurück nimmt den Punkt", not tool.is_drawing())
	await t.click(c + Vector2(-40, 40))
	await t.click(c + Vector2(-40, 40), MOUSE_BUTTON_RIGHT)
	t.check("Straße: Rechtsklick beendet", not tool.is_drawing())
	await t.key(KEY_PLUS)
	t.check("Straße: + hebt", tool.lift.offset > 0.0, tool.lift.offset)
	await t.key(KEY_MINUS)
	await t.key(KEY_3, true)
	t.check("Straße: Umschalt+3 = Raster", tool.mode == RoadTool.Mode.GRID)
	var gap: float = tool.grid_spacing
	await t.key(KEY_PLUS)
	t.check("Straße: + ändert den Abstand", tool.grid_spacing > gap, tool.grid_spacing)
	await t.key(KEY_1, true)
	await t.undo()
	t.check("Straße: Strg+Z", t.map.segments.size() == n0)
	await t.key(KEY_Y, false, true)
	await t.idle()
	await t.click(c + Vector2(-40, 40))
	await _esc(t, "Straße", drawing)


static func _houses(t: Object) -> void:
	var c: Vector2 = t.spot
	var h: Object = t.bm.houses
	await t.choose("house")
	var turn: float = h.house.turn
	await t.key(KEY_R)
	t.check("Gebäude: R dreht", not is_equal_approx(h.house.turn, turn), h.house.turn)
	turn = h.house.turn
	await t.press(t.bar_button("Drehen"))
	t.check("Gebäude: Knopf Drehen", not is_equal_approx(h.house.turn, turn), h.house.turn)
	var n0: int = t.map.buildings_placed.size()
	await t.click(c + Vector2(0, 22))
	await t.idle()
	t.check("Gebäude: Klick setzt", t.map.buildings_placed.size() == n0 + 1)
	await t.shot("gebaeude")
	await t.key(KEY_2, true)
	t.check("Gebäude: Umschalt+2 = Tauschen", h.bar.mode_of(&"house") == 1)
	await t.key(KEY_1, true)
	await t.undo()
	t.check("Gebäude: Strg+Z", t.map.buildings_placed.size() == n0)
	await t.choose("district")
	t.check("Viertel: Knopf Neu würfeln", t.bar_button("Neu würfeln") != null)
	await t.key(KEY_ESCAPE)
	t.check("Viertel: Esc zurück", t.tool() == "select")


static func _green(t: Object) -> void:
	var c: Vector2 = t.spot + Vector2(0, -45)
	var g: Object = t.bm.houses.green
	await t.choose("green")
	await t.key(KEY_1, true)
	t.check("Grün: Umschalt+1 = Einzeln", g.mode == GreenTool.Mode.SINGLE)
	var cards: Array = t.dock.context.get("_cards").get_children()
	await t.press(cards[2])
	var key: String = t.bm.houses.bar.green_key()
	t.check("Grün: Karte wählt Pflanze", g.species.size() == 1 and g.species[0] == key, key)
	await t.key(KEY_R)
	await t.key(KEY_R)
	var n0: int = t.map.greenery_objects.size()
	await t.click(c)
	t.check("Grün: Klick setzt", t.map.greenery_objects.size() == n0 + 1)
	var o: Dictionary = t.map.greenery_objects[-1]
	t.check("Grün: gewählte Art, 45° gedreht", o["key"] == key and o["rot"] == 45.0, o)
	await t.shot("gruen_einzeln")
	await t.key(KEY_2, true)
	var r: float = g.radius
	await t.key(KEY_PLUS)
	t.check("Grün: + vergrößert", g.radius > r, g.radius)
	await t.press(t.bar_button("Mischungen"))
	await t.press(t.dock.context.get("_cards").get_child(1))
	t.check("Grün: Karte Wald", t.bm.houses.bar.green_key() == "mix:wald" and g.species.size() > 1)
	var n1: int = t.map.greenery_objects.size()
	var p: Vector2 = await t.aim(c + Vector2(-60, -20))
	await t.move(p)
	await t.button(p, true)
	await t.move(p + Vector2(60, 0))
	t.check("Grün: Ziehen malt", t.map.greenery_objects.size() > n1)
	await t.shot("gruen_pinsel")
	await t.key(KEY_ESCAPE)
	t.check("Grün: Esc beendet den Strich", not g.is_drawing() and t.tool() == "green")
	await t.button(p, false)
	await t.undo()
	t.check("Grün: Strg+Z nimmt den Strich", t.map.greenery_objects.size() == n1)
	await t.key(KEY_4, true)
	var mixes: int = t.dock.context.get("_cards").get_child_count()
	t.check("Grün: Bewuchs zeigt nur Mischungen", mixes == 3, mixes)
	await t.key(KEY_3, true)
	await t.click(c)
	await _esc(t, "Grün-Linie", func() -> bool: return g.is_drawing())


static func _terrain(t: Object) -> void:
	var b: Object = t.bm.terrain.brush
	await t.choose("terrain")
	await t.key(KEY_2, true)
	t.check("Gelände: Umschalt+2", int(b.mode) == 1, b.mode)
	await t.key(KEY_1, true)
	var r: float = b.radius
	await t.key(KEY_PLUS)
	t.check("Gelände: + vergrößert", b.radius > r, b.radius)
	var c: Vector2 = t.spot + Vector2(-60, -90)
	var f: HeightField = t.bm.terrain.field
	var y0 := f.height_at(c.x, c.y)
	var p: Vector2 = await t.aim(c)
	await t.move(p)
	await t.button(p, true)
	await t.frames(12)
	t.check("Gelände: Ziehen hebt", f.height_at(c.x, c.y) > y0 + 0.05)
	await t.key(KEY_ESCAPE)
	t.check("Gelände: Esc beendet", not t.bm.terrain.get("_down") and t.tool() == "terrain")
	await t.button(p, false)
	await t.idle()
	await t.undo()
	t.check("Gelände: Strg+Z", absf(f.height_at(c.x, c.y) - y0) < 0.05)
	await t.key(KEY_ESCAPE)


static func _water(t: Object) -> void:
	var c: Vector2 = t.spot + Vector2(0, -80)
	var w: Object = t.input.water
	var rivers := func() -> int: return t.bm.terrain.field.waters.rivers.size()
	await t.choose("water")
	var n0: int = rivers.call()
	for x: int in [-60, 0, 60]:
		await t.click(c + Vector2(x, 0))
	await t.key(KEY_BACKSPACE)
	t.check("Wasser: Rücktaste", w.points.size() == 2, w.points.size())
	var width: float = w.bar.get("_vals")["breite"]
	await t.key(KEY_MINUS)
	t.check("Wasser: − ändert die Breite", w.bar.get("_vals")["breite"] < width)
	await t.shot("wasser")
	await t.press(t.bar_button("Fertig"))
	await t.idle()
	t.check("Wasser: Fertig baut den Fluss", rivers.call() == n0 + 1)
	await t.undo()
	t.check("Wasser: Strg+Z", rivers.call() == n0)
	await t.click(c)
	await _esc(t, "Wasser", func() -> bool: return not w.points.is_empty())


static func _square(t: Object, c: Vector2) -> void:
	for d: Vector2 in [Vector2(-14, -14), Vector2(14, -14), Vector2(14, 14)]:
		await t.click(c + d)


static func _areas(t: Object) -> void:
	var c: Vector2 = t.spot + Vector2(70, 60)
	var a: Object = t.bm.b6.areas
	await t.choose("zones")
	var n0: int = t.map.zones.size()
	await _square(t, c)
	await t.key(KEY_ENTER)
	t.check("Zonen: Enter schließt die Fläche", t.map.zones.size() == n0 + 1)
	await t.shot("zonen")
	var dense := func() -> String: return str(t.map.zones[-1].get("dichte", "–"))
	var d0: String = dense.call()
	var minus: Array = t.dock.context.find_children("*", "Button", true, false).filter(
		func(b: Button) -> bool:
			return b.is_visible_in_tree() and b.tooltip_text == "Dichte kleiner (−)"
	)
	await t.press(minus[0])
	t.check("Zonen: Dichte − wirkt", dense.call() != d0, dense.call())
	await t.undo()
	await t.key(KEY_3, true)
	await t.click(c + Vector2(6, -6))  # inside the triangle: its long side runs through c
	await t.key(KEY_DELETE)
	t.check("Zonen: Entf löscht die gewählte", t.map.zones.size() == n0)
	await t.undo()
	t.check("Zonen: Strg+Z", t.map.zones.size() == n0 + 1)
	await t.undo()
	await t.key(KEY_1, true)
	await t.click(c)
	await _esc(t, "Zonen", func() -> bool: return not a.zones.draft.is_empty())
	await t.choose("places")
	n0 = t.map.places.size()
	await t.key(KEY_2, true)
	await t.click(c)
	t.check("Orte: Klick setzt", t.map.places.size() == n0 + 1)
	await t.shot("orte")
	await t.key(KEY_DELETE)
	t.check("Orte: Entf löscht", t.map.places.size() == n0)
	await t.choose("start")
	n0 = t.map.starts.size()
	await t.key(KEY_2, true)
	await t.click(t.spot + Vector2(-30, 8))
	t.check("Start: Klick setzt weiteren", t.map.starts.size() == n0 + 1)
	await t.undo()
	t.check("Start: Strg+Z", t.map.starts.size() == n0)


static func _stops(t: Object) -> void:
	var c: Vector2 = t.spot + Vector2(10, 5)
	await t.choose("stop")
	var n0: int = t.map.stops.size()
	await t.click(c)
	t.check("Haltepunkt: Klick setzt", t.map.stops.size() == n0 + 1)
	await t.click(c)
	t.check("Haltepunkt: zweiter Klick löscht nicht", t.map.stops.size() == n0 + 1)
	await t.undo()
	t.check("Haltepunkt: Strg+Z", t.map.stops.size() == n0)
	await t.key(KEY_ESCAPE)
	t.check("Haltepunkt: Esc zurück", t.tool() == "select")
