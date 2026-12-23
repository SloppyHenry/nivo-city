class_name TestTownMap
extends RefCounted
## A generated town for tests: flat land from the template, a street grid with a main street,
## a dead end with a turning circle and three districts.

const DIR := "user://karten_test/stadt"
const LINES: Array[float] = [-270.0, -180.0, -90.0, 0.0, 90.0, 180.0, 270.0]
## Dead end inside the block (45, …): its turning circle lies far from any grid street.
const DEAD_END := Vector2(45.0, 40.0)


## Saves the town as a map and returns its folder ("" on failure).
static func save() -> String:
	return DIR if MapStore.save_map(create(), DIR) else ""


static func create(seed_no: int = 11) -> MapData:
	var map := MapTemplates.create(MapTemplates.KIND_EMPTY, 1, seed_no, "Teststadt")
	var n := LINES.size()
	for z: float in LINES:
		for x: float in LINES:
			map.nodes.append({"id": map.nodes.size(), "x": x, "z": z, "y": 0.0})
	for row: int in n:
		for col: int in n:
			var at := row * n + col
			if col + 1 < n:
				_street(map, at, at + 1, "MAIN" if row == 3 else "GRID")
			if row + 1 < n:
				_street(map, at, at + n, "COLLECTOR" if col == 1 else "GRID")
	_dead_end(map)
	map.areas = [
		{"name": "TÜRMEVIERTEL", "rect": [-280.0, -280.0, 280.0, -90.0], "polygon": []},
		{"name": "ALTSTADT", "rect": [-280.0, -90.0, 280.0, 90.0], "polygon": []},
		{"name": "WOHNBLOCKS", "rect": [-280.0, 90.0, 280.0, 280.0], "polygon": []},
	]
	return map


static func _dead_end(map: MapData) -> void:
	var a := map.nodes.size()
	map.nodes.append({"id": a, "x": DEAD_END.x, "z": 90.0, "y": 0.0})
	map.nodes.append({"id": a + 1, "x": DEAD_END.x, "z": DEAD_END.y, "y": 0.0})
	_street(map, a, a + 1, "GRID")
	map.cul_de_sacs.append({"x": DEAD_END.x, "z": DEAD_END.y, "radius": 11.0})


static func _street(map: MapData, a: int, b: int, cls: String) -> void:
	(
		map
		. segments
		. append(
			{
				"id": map.segments.size(),
				"a": a,
				"b": b,
				"class": cls,
				"kind": "strasse",
				"name": "",
				"points": [],
			}
		)
	)
