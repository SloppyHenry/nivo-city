extends RefCounted
## Teil von `ui_e2e.gd`: misst die Höhe der Bau-Oberfläche je Werkzeug.


## Höhe der Bau-Oberfläche je Werkzeug (unten: Leiste plus Unterwerkzeug-Zeile; Ecke oben).
static func run(test: Object) -> void:
	var dock: Node = test.call("_bm").get("dock")
	var limit := 0.12 * 360.0
	for id: StringName in [
		&"select", &"start", &"street", &"district", &"house", &"green", &"terrain"
	]:
		dock.emit_signal("tool_selected", id)
		dock.call("set_tool", id)
		await test.call("_frames", 20)
		var bar: Control = dock.find_child("Leiste", true, false)
		var sub: Control = dock.find_child("Unterwerkzeuge", true, false)
		var corner: Control = dock.find_child("Ecke", true, false)
		var rect: Rect2 = bar.get_global_rect()
		if sub.visible:
			rect = rect.merge(sub.get_global_rect())
		var h := rect.size.y + 3.0
		print(
			"UI HÖHE ",
			id,
			" unten ",
			snappedf(h, 0.1),
			" px = ",
			snappedf(h / 3.6, 0.1),
			" %  Ecke ",
			snappedf(corner.size.y / 3.6, 0.1),
			" %"
		)
		test.call("_check", "Höhe %s ≤ 12 %%" % id, h <= limit and corner.size.y <= limit, str(h))
		if id in [&"street", &"house", &"terrain"]:
			await test.call("_shot", "bau_" + str(id))
	dock.call("set_tool", &"select")
	dock.emit_signal("tool_selected", &"select")
