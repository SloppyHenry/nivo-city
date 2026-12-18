extends RefCounted
## Endurance run of the lane traffic: builds graph, signals, lane network and cars and
## simulates N seconds at 30 steps per second. Reports per minute: standing cars, ghosts,
## emergency jumps, near collisions (< 2 m, without ghosts), mean speed and how jerky the
## driving is (mean change of speed in m/s²). Works with the Rust traffic and with the
## GDScript version. Started by lane_soak.gd (loaded at run time, so the autoloads exist).

const DT := 1.0 / 30.0

var _last := PackedFloat32Array()
var _jerk := 0.0
var _jerk_n := 0


func run(root: Window, seconds: int, cars: int) -> void:
	var plan := StreetPlanData.load_file(StreetBuilder.PLAN, GroundHeight.new())
	var graph := StreetGraph.build(plan)
	var layout := GraphTrafficLayout.build(graph, plan)
	var controller := TrafficLightController.new()
	controller.setup_layout(layout)
	var net := LaneNet.build(graph, plan, layout)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var router := LaneRouter.create(net, rng)
	var traffic := VehicleTraffic.new()
	root.add_child(traffic)
	traffic.set_process(false)
	traffic.spawn_lanes(cars, router, controller, rng)
	print("LANES pieces=%d native=%s" % [net.pieces.size(), traffic.sim != null])
	var near := 0
	for k: int in seconds * 30:
		controller.tick(DT)
		traffic.step(DT)
		var cars_now := _cars(traffic)
		_count_jerk(cars_now)
		if k % 30 == 0:
			near += _near_pairs(cars_now)
		if (k + 1) % 1800 == 0:
			_report(traffic, cars_now, (k + 1) / 30, near)


## Per car: position, speed, ghost.
func _cars(traffic: VehicleTraffic) -> Array:
	var out: Array = []
	if traffic.sim != null:
		var st: PackedFloat32Array = traffic.sim.call(&"state")
		var n := traffic.native_stride
		for i: int in st.size() / n:
			var k := i * n
			out.append([Vector3(st[k], st[k + 1], st[k + 2]), st[k + 5], st[k + 8] > 0.5])
		return out
	for veh: Vehicle in traffic.vehicles:
		var d := veh.driver as LaneDriver
		out.append([Vector3(d.position().x, d.height(), d.position().y), d.speed, d.ghost])
	return out


func _count_jerk(cars: Array) -> void:
	if _last.size() == cars.size():
		for i: int in cars.size():
			_jerk += absf(float(cars[i][1]) - _last[i]) / DT
			_jerk_n += 1
	_last.resize(cars.size())
	for i: int in cars.size():
		_last[i] = float(cars[i][1])


func _near_pairs(cars: Array) -> int:
	var count := 0
	for i: int in cars.size():
		for j: int in range(i + 1, cars.size()):
			if cars[i][2] or cars[j][2]:
				continue
			if (cars[i][0] as Vector3).distance_to(cars[j][0]) < 2.0:
				count += 1
	return count


func _report(traffic: VehicleTraffic, cars: Array, t: int, near: int) -> void:
	var standing := 0
	var ghosts := 0
	var speed := 0.0
	for c: Array in cars:
		standing += 1 if float(c[1]) < 0.1 else 0
		ghosts += 1 if c[2] else 0
		speed += float(c[1])
	var jumps := 0
	if traffic.sim != null:
		jumps = int(traffic.sim.call(&"respawns"))
	else:
		for veh: Vehicle in traffic.vehicles:
			jumps += (veh.driver as LaneDriver).respawns
	var mean := speed / maxf(1.0, cars.size())
	var jerk := _jerk / maxf(1.0, _jerk_n)
	print(
		(
			"SOAK t=%ds autos=%d stehen=%d geister=%d spruenge=%d nah=%d tempo=%.2f ruck=%.3f"
			% [t, cars.size(), standing, ghosts, jumps, near, mean, jerk]
		)
	)
