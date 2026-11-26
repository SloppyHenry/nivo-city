class_name RoadMover
extends RefCounted
## Zustand des Werkzeugs „Verschieben“ im [RoadTool]: gewählter Knoten, Vorschau, Ablegen.
## Die Datenänderung macht [RoadMove].

var tool: RoadTool
var node := -1
var _target := {}
var _pos := Vector2.ZERO
var _radius := 3.0


func is_active() -> bool:
	return node >= 0


func reset() -> void:
	node = -1
	_target = {}


func motion(world: Vector2, radius: float, screen: Vector2) -> void:
	_pos = world
	_radius = radius
	var map := tool.editor.map
	if node < 0:
		var near := RoadMove.pick(map, world, radius)
		if near >= 0:
			tool.label.show_at(screen, "Knoten verschieben", true)
		else:
			tool.label.visible = false
		return
	_target = RoadMove.snap(map, node, world, radius)
	var ev := RoadMove.evaluate(map, node, _target["pos"])
	var found := RoadBlockers.find(
		map, tool.houses, tool.kit, tool.hidden_skip(), RoadBlockers.zones(ev["lines"])
	)
	ev["found"] = found
	ev["info"]["blocked"] = RoadBlockers.count(found)
	tool.current = ev
	tool.preview.show_lines(ev["lines"], ev["valid"], tool.editor.ground, found)
	tool.label.show_at(screen, RoadLabel.describe(ev["info"]), ev["valid"])


## Erster Klick greift den Knoten, der zweite legt ihn ab.
func press() -> bool:
	var map := tool.editor.map
	if node < 0:
		node = RoadMove.pick(map, _pos, _radius)
		return node >= 0
	var ev := tool.current
	if _target.is_empty() or ev.is_empty() or not ev["valid"]:
		return false
	var id := node
	var target := _target
	var ok := tool.run(
		"Knoten verschieben",
		ev["found"],
		func() -> Dictionary:
			var res := RoadMove.apply(map, id, target, ev)
			if not res.is_empty():
				RoadBlockers.remove_from_map(map, ev["found"])
			return res
	)
	if ok:
		tool.cancel()
	return ok
