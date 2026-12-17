extends RefCounted
## Part of `ui_e2e.gd`: measures the map editor frame per tool. The context bar bottom
## centre shows only what the tool needs (none for select, start and demolish), the
## properties on the right stay closed without a selection, and the bars leave most of
## the screen to the map.

## Tools without a context bar.
const NO_BAR := [&"select", &"start", &"demolish"]


static func run(test: Object) -> void:
	var dock: Node = test.call("_bm").get("dock")
	var vp: Vector2 = dock.get_viewport().get_visible_rect().size
	var top: Control = dock.find_child("LeisteOben", true, false)
	var status: Control = dock.find_child("Statuszeile", true, false)
	test.call("_check", "Leiste oben ≤ 8 %", top.size.y <= 0.08 * vp.y, str(top.size.y))
	test.call("_check", "Statuszeile ≤ 6 %", status.size.y <= 0.06 * vp.y, str(status.size.y))
	for id: StringName in [
		&"select", &"start", &"street", &"district", &"house", &"green", &"terrain", &"demolish"
	]:
		dock.call("set_tool", id)
		dock.emit_signal("tool_selected", id)
		await test.call("_frames", 20)
		var bar: Control = dock.find_child("Kontextleiste", true, false)
		var props: Control = dock.find_child("Eigenschaften", true, false)
		var h: float = bar.size.y if bar.visible else 0.0
		print("UI HÖHE ", id, " Kontextleiste ", snappedf(h / vp.y * 100.0, 0.1), " %")
		if id in NO_BAR:
			test.call("_check", "keine Leiste unten bei %s" % id, not bar.visible)
		else:
			test.call("_check", "Leiste %s ≤ 25 %%" % id, bar.visible and h <= 0.25 * vp.y, str(h))
			var r: Rect2 = bar.get_global_rect()
			test.call("_check", "Leiste %s im Bild" % id, Rect2(Vector2.ZERO, vp).encloses(r))
		test.call("_check", "Eigenschaften zu bei %s" % id, not props.visible)
		if id in [&"street", &"house", &"terrain"]:
			await test.call("_shot", "bau_" + str(id))
	dock.call("set_tool", &"select")
	dock.emit_signal("tool_selected", &"select")
