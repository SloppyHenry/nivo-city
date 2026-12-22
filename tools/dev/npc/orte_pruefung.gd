extends SceneTree
## Which places with visitors (shops, cafés, pubs, clubs …) people can reach on foot, and why
## not the others: every model of the default map is handed to the crowd sim alone, with and
## without the roadways, and the streets around its door are looked up in the plan.
##   godot --headless --path . --script tools/dev/start.gd -- \
##     res://tools/dev/npc/orte_pruefung.gd [alle]
## End: "ORTE ERGEBNIS <kind> <reachable> / <all>, Hauptnetz <n>" per kind; the last number:
## the sidewalk next to the door hangs together with the largest part of the network.
## `alle` lists each missing place.

const KINDS: Array[String] = [
	"Laden",
	"Essen",
	"Bar",
	"Bank",
	"Tisch",
	"Halt",
	"Plakat",
	"Eimer",
	"Trinkbrunnen",
	"Spiel",
	"Stand",
	"Sehenswert",
	"Imbiss",
	"Wohnhaus",
	"Gebäude",
	"Tür",
	"Kneipentür",
	"Club"
]
const WANTED: Array[int] = [0, 1, 2, 17, 12, 13, 14]
const CLASSES: Array[String] = [
	"MAIN",
	"BOULEVARD",
	"COLLECTOR",
	"GRID",
	"RESIDENTIAL",
	"LANE",
	"FOOTPATH",
	"GRAVEL",
	"FOREST",
	"HIGHWAY",
	"RAMP",
	"STAIRS"
]

var _city: Node
var _graph: SidewalkGraph
var _plan: StreetPlanData


func _process(_delta: float) -> bool:
	var trace: GDScript = load("res://tests/helpers/sim_trace.gd")
	_city = trace.call("build_city", root, [0.0])
	var life: CityLife = _city.get("life")
	_graph = life.walks.graph
	_plan = PlanBasis.of(MapSource.LEGACY_PLAN).plan
	var models: PackedStringArray = life.citizens.place_models
	var data: PackedFloat32Array = life.citizens.place_data
	var real := _crowd(true)
	var free := _crowd(false)
	var main := _main_net()
	var sums := {}
	var why := {}
	for i: int in models.size():
		var one := PackedStringArray([models[i]])
		var at := data.slice(i * 4, i * 4 + 4)
		free.call(&"set_places", one, at)
		var spots: PackedFloat32Array = free.call(&"place_spots")
		if spots.is_empty() or not int(spots[0]) in WANTED:
			continue
		var kind := int(spots[0])
		real.call(&"set_places", one, at)
		var got: PackedFloat32Array = real.call(&"place_spots")
		var ok := not got.is_empty() and int(got[0]) == kind
		var s: Array = sums.get(kind, [0, 0, 0])
		var net := ok and main.has(_graph.nearest_node(Vector2(got[1], got[2])))
		sums[kind] = [int(s[0]) + int(ok), int(s[1]) + 1, int(s[2]) + int(net)]
		if ok:
			continue
		var spot := Vector2(spots[1], spots[2])
		var reason := _reason(spot, Vector2(at[0], at[1]))
		var key := "%s: %s" % [KINDS[kind], reason]
		why[key] = int(why.get(key, 0)) + 1
		if "alle" in OS.get_cmdline_user_args() or kind in [2, 17]:
			print("  %s %s: %s | %s" % [models[i], spot.round(), reason, _streets(spot)])
	var keys: Array = why.keys()
	keys.sort()
	for k: String in keys:
		print("  %4d %s" % [why[k], k])
	for k: int in WANTED:
		if sums.has(k):
			print("ORTE ERGEBNIS %s %d / %d, Hauptnetz %d" % ([KINDS[k]] + (sums[k] as Array)))
	_city.free()
	quit()
	return true


## Nodes of the largest connected part of the sidewalks.
func _main_net() -> Dictionary:
	var seen := {}
	var best := {}
	for start: int in _graph.nodes.size():
		if seen.has(start):
			continue
		var part := {start: true}
		var todo: Array[int] = [start]
		while not todo.is_empty():
			for nb: int in _graph.neighbors[todo.pop_back()]:
				if not part.has(nb):
					part[nb] = true
					todo.append(nb)
		seen.merge(part)
		if part.size() > best.size():
			best = part
	return best


func _crowd(roads: bool) -> RefCounted:
	var neighbors: Array[PackedInt32Array] = []
	for n: Array in _graph.neighbors:
		neighbors.append(PackedInt32Array(n))
	var crowd: RefCounted = ClassDB.instantiate(&"CrowdSimNative")
	crowd.call(
		&"setup", PackedVector2Array(_graph.nodes), neighbors, PackedInt32Array(), _graph.sidewalk_y
	)
	crowd.call(&"set_walkway", _graph.heights, _graph.room)
	if roads:
		crowd.call(&"set_roads", _graph.roads)
	return crowd


## Why nobody gets to the door at [param spot] of the building around [param mid].
func _reason(spot: Vector2, mid: Vector2) -> String:
	var node := INF
	for n: Vector2 in _graph.nodes:
		node = minf(node, n.distance_to(spot))
	var by := _nearest(spot, false)
	var cls := CLASSES[int(by[1])] if int(by[1]) >= 0 else "keine"
	var far := "nah" if float(by[0]) < 14.0 else ("mittel" if float(by[0]) < 30.0 else "weit")
	var turned := float(by[0]) > float(_nearest(mid, false)[0]) + 1.0
	var out := "Tür an %s (%s)" % [cls, far]
	if turned:
		out += ", Tür abgewandt"
	return out + (", Gehweg < 25 m hinter Fahrbahn" if node < 25.0 else ", kein Gehweg < 25 m")


## Nearest road of the plan: [distance from its asphalt edge, class, name]; with
## [param walk] only roads with a sidewalk.
func _nearest(p: Vector2, walk: bool) -> Array:
	var best := [INF, -1, ""]
	for r: StreetPlanData.Poly in _plan.roads:
		if r.cls < 0 or (walk and StreetGraph.SIDEWALK_WIDTH[r.cls] <= 0.0):
			continue
		for j: int in r.points.size() - 1:
			var a := Vector2(r.points[j].x, r.points[j].z)
			var b := Vector2(r.points[j + 1].x, r.points[j + 1].z)
			var d := Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p)
			d -= StreetGraph.road_half(r.cls)
			if d < float(best[0]):
				best = [d, r.cls, r.name]
	return best


func _streets(spot: Vector2) -> String:
	var a := _nearest(spot, false)
	var b := _nearest(spot, true)
	return "nächste %s %.0f m, mit Gehweg %.0f m" % [CLASSES[int(a[1])], a[0], b[0]]
