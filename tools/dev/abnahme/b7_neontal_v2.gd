extends SceneTree
## B7: Neontal v2 – Gelände unterlegen, Gebiete lockern, Ränder kürzen, Netz heilen.
## Eingabe: `tools/dev/data/neontal_v1/karte.json` (Stand B1, unverändert);
## Ausgabe: `resources/karten/neontal/karte.json` (Kartenformat v2). Immer gleiches Ergebnis.
##   godot --headless --path . -s tools/dev/abnahme/b7_neontal_v2.gd [-- out:<Ordner>]

const BASE := "res://tools/dev/data/neontal_v1"
const OUT := "res://resources/karten/neontal"
const NetEdit := preload("res://tools/dev/abnahme/b7_net_edit.gd")
const Areas := preload("res://tools/dev/abnahme/b7_areas.gd")
const Terrain := preload("res://tools/dev/abnahme/b7_terrain.gd")
## Straßen- und Gleisenden reichen höchstens so weit über die Gebiete hinaus.
const TAIL := 20.0
const EDGE := 10.0
const TURN_RADIUS := 11.0


func _initialize() -> void:
	var out := OUT
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("out:"):
			out = arg.substr(4)
	var map := MapStore.load_map(BASE)
	if map == null:
		push_error("Basis nicht ladbar: %s" % [MapStore.last_errors])
		quit(1)
		return
	var report := _transform(map)
	if not MapStore.save_map(map, out):
		push_error("Speichern: %s" % [MapStore.last_errors])
		quit(1)
		return
	print("B7 NEONTAL v2 -> %s" % out)
	for line: String in report:
		print("  ", line)
	quit(0)


func _transform(map: MapData) -> Array[String]:
	var rep: Array[String] = []
	NetEdit.fix_bridge(map)
	rep.append("Gebiete gelockert: %d" % Areas.loosen(map))
	var area := _area_bounds(map)
	var ends := NetEdit.trim_tails(map, area.grow(TAIL))
	rep.append("Enden gekürzt: %d" % ends.size())
	rep.append("Inseln entfernt: %d Segmente" % NetEdit.drop_islands(map))
	rep.append("Lücken geschlossen: %d" % NetEdit.close_gaps(map))
	var bounds := _content_bounds(map).grow(EDGE)
	map.bounds = bounds
	map.size = bounds.size
	var turns := _turnarounds(map)
	rep.append("Wendehämmer neu: %d" % turns)
	var field := Terrain.build(map)
	var rounds := Terrain.limit_grades(map, field)
	map.terrain = TerrainCodec.encode(field)
	rep.append("Gelände %dx%d Zellen, Glättungsrunden %d" % [field.cols, field.rows, rounds])
	rep.append_array(Terrain.violations_after(map, field))
	return rep


## Kasten um alle Gebiete.
func _area_bounds(map: MapData) -> Rect2:
	var r := Rect2(map.areas[0]["rect"][0], map.areas[0]["rect"][1], 0.0, 0.0)
	for a: Dictionary in map.areas:
		var q: Array = a["rect"]
		r = r.expand(Vector2(q[0], q[1])).expand(Vector2(q[2], q[3]))
	return r


## Kasten um Gebiete und Netz.
func _content_bounds(map: MapData) -> Rect2:
	var r := _area_bounds(map)
	for n: Dictionary in map.nodes:
		r = r.expand(Vector2(n["x"], n["z"]))
	return r


## Wendehammer an jedem echten Straßenende, das noch keinen hat. Liefert die Zahl.
func _turnarounds(map: MapData) -> int:
	var found := MapDeadEnds.find(map, MapGeometry.node_index(map))
	for p: Vector2 in found:
		map.cul_de_sacs.append(
			{"x": snappedf(p.x, 0.01), "z": snappedf(p.y, 0.01), "radius": TURN_RADIUS}
		)
	return found.size()
