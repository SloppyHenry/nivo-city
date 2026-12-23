extends RefCounted
## Measures the people budget around the player in the real city (with buildings, so
## with doorsteps): budget at sample spots per hour, then a run with the recycler at the
## busiest spot (people out and about, parked, lingering at doorsteps, fullest patch).
## Started by crowd_budget.gd (loaded at run time, so the autoloads exist).

## The quarter with the most pubs on the default map.
const PUBS := Vector2(-300.0, 50.0)
const DT := 0.1
const PEOPLE := 320
const KEEP := 140.0
## Index of the place kind Doorstep in crowd_places.rs.
const DOORSTEP := 15
const CELL := 10.0


func run(root: Window) -> void:
	var args := OS.get_cmdline_user_args()
	var hours := float(args[0]) if args.size() > 0 else 14.0
	var seconds := float(args[1]) if args.size() > 1 else 180.0
	var city: GDScript = load("res://tests/helpers/real_city.gd")
	var graph: SidewalkGraph = city.call("walks").graph
	var controller: TrafficLightController = city.call("controller")
	var buildings: Array[GlbPlacement] = city.call("placements")
	var none: Array[StreetFurniturePlanner.FurnitureSpec] = []
	var places := CityPlaces.collect(buildings, none)
	var s := CitizenSpawner.new()
	s.place_models = places[0]
	s.place_data = places[1]
	s.recycle = false
	root.add_child(s)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	s.spawn(PEOPLE, graph, controller, rng)
	var crowd: RefCounted = s.crowd
	var stats: PackedInt32Array = crowd.call(&"place_stats")
	print("Orte: Gebäude %d, Eingänge %d" % [stats[14], stats[15]])
	var best := _survey(crowd, graph)
	crowd.call(&"set_hours", hours)
	var at: Vector2 = graph.nodes[best]
	print("Lauf um %s, %.0f Uhr" % [at, hours])
	_run(s, graph, controller, Vector3(at.x, 2.0, at.y), seconds)
	s.free()
	controller.free()


## Budget at 6 spots per hour; returns the node with the highest budget at 14 h.
func _survey(crowd: RefCounted, graph: SidewalkGraph) -> int:
	var spots: Array[int] = []
	for k: int in 6:
		spots.append(k * graph.nodes.size() / 6 + 7)
	var best := spots[0]
	var top := -1
	for h: float in [3.0, 8.0, 14.0, 20.0]:
		crowd.call(&"set_hours", h)
		var row := []
		for n: int in spots:
			var b: Vector2i = crowd.call(&"budget", graph.nodes[n], KEEP)
			row.append(b.x)
			if h == 14.0 and b.x > top:
				top = b.x
				best = n
		print("Budget %2.0f Uhr: %s" % [h, row])
	var night := []
	for h: float in [14.0, 21.0, 23.0, 1.0, 4.0]:
		crowd.call(&"set_hours", h)
		night.append((crowd.call(&"budget", PUBS, KEEP) as Vector2i).x)
	print("Kneipenviertel 14, 21, 23, 1, 4 Uhr: %s" % [night])
	return best


func _run(
	s: CitizenSpawner, graph: SidewalkGraph, ctrl: TrafficLightController, cam: Vector3, t: float
) -> void:
	var rec := CitizenRecycler.new()
	var crowd: RefCounted = s.crowd
	for step: int in int(t / DT) + 1:
		if step % int(30.0 / DT) == 0:
			var b: Vector2i = crowd.call(&"budget", Vector2(cam.x, cam.z), KEEP)
			var parked: PackedByteArray = crowd.call(&"parked")
			print(
				(
					"t=%4ds Budget %d, unterwegs %d, geparkt %d, am Eingang %d, vollste Zelle %d"
					% [step * DT, b.x, b.y, parked.count(1), _at_doors(crowd), _fullest(s)]
				)
			)
		ctrl.tick(DT)
		rec.process(s, graph, cam, DT)
		s.step(DT)


func _at_doors(crowd: RefCounted) -> int:
	var info: PackedInt32Array = crowd.call(&"brain_info")
	var n := 0
	for i: int in info.size() / 6:
		n += int(info[i * 6 + 1] == DOORSTEP)
	return n


func _fullest(s: CitizenSpawner) -> int:
	var parked: PackedByteArray = s.crowd.call(&"parked")
	var cells := {}
	var top := 0
	for i: int in s.citizens.size():
		if parked[i] == 1:
			continue
		var p: Vector2 = s.citizens[i].brain.position
		var key := Vector2i(floori(p.x / CELL), floori(p.y / CELL))
		cells[key] = int(cells.get(key, 0)) + 1
		top = maxi(top, cells[key])
	return top
