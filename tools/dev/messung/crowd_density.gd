extends SceneTree
## Measures where the passers-by gather: builds the server city (like the reference run),
## lets the crowd run for a while at a fixed hour and prints the busiest 10 m cells with
## what the people there do, plus the most popular destinations.
## With x and z the recycler keeps the people around a standing camera there (as in the game).
## Call: godot --headless --path . -s res://tools/dev/messung/crowd_density.gd -- [hours] [seconds] [x z]

const DT := 0.1
const CELL := 10.0
const STATES := ["gehen", "warten", "queren", "pause"]
## Index of the place kind Doorstep in crowd_places.rs.
const DOORSTEP := 15

var cam := Vector3.INF
## Position of every person at the last report (to see who did not get anywhere).
var _before: Array = []


func _process(_delta: float) -> bool:
	var args := OS.get_cmdline_user_args()
	var hours := float(args[0]) if args.size() > 0 else 3.0
	var seconds := float(args[1]) if args.size() > 1 else 300.0
	var trace: GDScript = load("res://tests/helpers/sim_trace.gd")
	var time := [0.0]
	var city: Node = trace.call("build_city", root, time)
	var life: Variant = city.get("life")
	var crowd: RefCounted = life.citizens.crowd
	crowd.call(&"set_hours", hours)
	var stats: PackedInt32Array = crowd.call(&"place_stats")
	var kinds := stats.size() / 2
	print("Orte: Gebäude %d, Eingänge %d" % [stats[kinds - 2], stats[kinds - 1]])
	print("DICHTE Stunde=%.1f Leute=%d" % [hours, life.citizens.citizens.size()])
	cam = Vector3.INF
	if args.size() > 3:
		cam = Vector3(float(args[2]), 0.0, float(args[3]))
	var recycler: RefCounted = load("res://src/world/citizens/citizen_recycler.gd").new()
	var steps := int(seconds / DT)
	for step: int in steps + 1:
		if step % int(60.0 / DT) == 0:
			_report(life, crowd, step * DT)
		time[0] = float(time[0]) + DT
		life.controller.tick(DT)
		life.vehicles.step(DT)
		if cam != Vector3.INF:
			recycler.call(&"process", life.citizens, life.citizens.get(&"_graph"), cam, DT)
		life.citizens.step(DT)
	city.free()
	quit()
	return true


func _report(life: Variant, crowd: RefCounted, t: float) -> void:
	var info: PackedInt32Array = crowd.call(&"brain_info")
	var n: int = life.citizens.citizens.size()
	var parked: PackedByteArray = crowd.call(&"parked")
	var doorstep := 0
	for i: int in n:
		doorstep += int(info[i * 6 + 1] == DOORSTEP)
	if cam != Vector3.INF:
		var b: Vector2i = crowd.call(&"budget", Vector2(cam.x, cam.z), 140.0)
		print("   Budget %d, unterwegs %d" % [b.x, b.y])
	print("   geparkt %d, am Eingang %d" % [parked.count(1), doorstep])
	_poses(crowd, n)
	var states := [0, 0, 0, 0]
	var visiting := 0
	var cells := {}
	var goals := {}
	for i: int in n:
		var st := info[i * 6]
		states[st] += 1
		if info[i * 6 + 1] >= 0:
			visiting += 1
		var g := info[i * 6 + 4]
		if g >= 0:
			goals[g] = int(goals.get(g, 0)) + 1
		var p: Vector2 = life.citizens.citizens[i].brain.position
		if cam != Vector3.INF and Vector2(cam.x, cam.z).distance_to(p) > 140.0:
			continue
		var key := Vector2i(floori(p.x / CELL), floori(p.y / CELL))
		var e: Array = cells.get(key, [0, 0, 0, 0, 0, 0])
		e[0] += 1
		e[1 + st] += 1
		e[5] += int(info[i * 6 + 1] >= 0)
		cells[key] = e
	print(
		(
			"t=%4ds  gehen %d warten %d queren %d pause %d  besuchen %d"
			% [int(t), states[0], states[1], states[2], states[3], visiting]
		)
	)
	var keys: Array = cells.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool: return cells[a][0] > cells[b][0])
	for k: int in mini(5, keys.size()):
		var e: Array = cells[keys[k]]
		print(
			(
				"   Zelle %s: %d Leute (gehen %d warten %d queren %d pause %d besuchen %d)"
				% [keys[k] * int(CELL), e[0], e[1], e[2], e[3], e[4], e[5]]
			)
		)
	var still := 0
	var still_hot := 0
	for i: int in mini(n, _before.size()):
		var p: Vector2 = life.citizens.citizens[i].brain.position
		if p.distance_to(_before[i]) < 3.0:
			still += 1
			if not keys.is_empty() and Vector2i(floori(p.x / CELL), floori(p.y / CELL)) == keys[0]:
				still_hot += 1
	print(
		(
			"   seit letztem Bericht < 3 m bewegt: %d, davon in der vollsten Zelle %d"
			% [still, still_hot]
		)
	)
	_before.clear()
	for i: int in n:
		_before.append(life.citizens.citizens[i].brain.position)
	# Where the busiest patch's people stand: node, its neighbours, its component's size.
	if not keys.is_empty():
		var graph: Variant = life.citizens.get(&"_graph")
		var hot: Vector2i = keys[0]
		var nodes := {}
		for i: int in n:
			var p: Vector2 = life.citizens.citizens[i].brain.position
			if Vector2i(floori(p.x / CELL), floori(p.y / CELL)) == hot:
				nodes[info[i * 6 + 5]] = int(nodes.get(info[i * 6 + 5], 0)) + 1
		for node: int in nodes:
			print(
				(
					"     Knoten %d: %d Leute, Nachbarn %s, Netzteil %d Knoten"
					% [node, nodes[node], graph.neighbors[node], _component(graph, node)]
				)
			)
	var gk: Array = goals.keys()
	gk.sort_custom(func(a: Variant, b: Variant) -> bool: return goals[a] > goals[b])
	var top := []
	for k: int in mini(5, gk.size()):
		top.append("%d×%d" % [gk[k], goals[gk[k]]])
	print("   Ziele: %s (verschiedene %d)" % [", ".join(top), gk.size()])


func _component(graph: Variant, start: int) -> int:
	var seen := {start: true}
	var todo := [start]
	while not todo.is_empty():
		var k: int = todo.pop_back()
		for nb: int in graph.neighbors[k]:
			if not seen.has(nb):
				seen[nb] = true
				todo.append(nb)
	return seen.size()


## Who does what right now (pose index 18 of the crowd state): talking, looking at
## something, sitting, eating, inside.
func _poses(crowd: RefCounted, n: int) -> void:
	var st: PackedFloat32Array = crowd.call(&"state")
	var stride: int = ClassDB.class_get_integer_constant(&"CrowdSimNative", &"STRIDE")
	var count := {}
	for i: int in n:
		var p := int(st[i * stride + 18])
		count[p] = int(count.get(p, 0)) + 1
	print(
		(
			"   Posen: reden %d, schauen %d, sitzen %d, essen %d, drinnen %d"
			% [count.get(5, 0), count.get(7, 0), count.get(2, 0), count.get(6, 0), count.get(3, 0)]
		)
	)
