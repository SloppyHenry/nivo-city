extends SceneTree
## Endurance run of the lane traffic without a window: builds graph, signals,
## lane network and cars and simulates N seconds (default 300) at 30 steps
## per second. Reports per minute: pieces driven, standing cars, ghosts,
## emergency jumps, near collisions (< 2 m, without ghosts).
## Call: godot --headless --path . -s res://tools/dev/messung/lane_soak.gd -- [seconds] [cars]

const DT := 1.0 / 30.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var seconds := int(args[0]) if args.size() > 0 else 300
	var cars := int(args[1]) if args.size() > 1 else 60
	var plan := StreetPlanData.load_file(StreetBuilder.PLAN, GroundHeight.new())
	var graph := StreetGraph.build(plan)
	var layout := GraphTrafficLayout.build(graph, plan)
	var controller := TrafficLightController.new()
	controller.setup_layout(layout)
	var t0 := Time.get_ticks_msec()
	var net := LaneNet.build(graph, plan, layout)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var router := LaneRouter.create(net, rng)
	print(
		(
			"LANES pieces=%d lanes=%d ms=%d"
			% [net.pieces.size(), net.lane_indices().size(), Time.get_ticks_msec() - t0]
		)
	)
	var traffic := VehicleTraffic.new()
	root.add_child(traffic)
	traffic.set_process(false)
	traffic.spawn_lanes(cars, router, controller, rng)
	_run(traffic, controller, seconds)
	quit()


func _run(traffic: VehicleTraffic, controller: TrafficLightController, seconds: int) -> void:
	var near := 0
	var steps := seconds * 30
	for k: int in steps:
		controller.tick(DT)
		traffic.step(DT)
		if k % 30 == 0:
			near += _near_pairs(traffic)
		if (k + 1) % 1800 == 0:
			_report(traffic, (k + 1) / 30, near)


func _near_pairs(traffic: VehicleTraffic) -> int:
	var count := 0
	var v := traffic.vehicles
	for i: int in v.size():
		for j: int in range(i + 1, v.size()):
			var a := v[i].driver as LaneDriver
			var b := v[j].driver as LaneDriver
			if a.ghost or b.ghost:
				continue
			var pa := Vector3(a.position().x, a.height(), a.position().y)
			var pb := Vector3(b.position().x, b.height(), b.position().y)
			if pa.distance_to(pb) < 2.0:
				count += 1
	return count


func _report(traffic: VehicleTraffic, t: int, near: int) -> void:
	var done := 0
	var standing := 0
	var ghosts := 0
	var jumps := 0
	for veh: Vehicle in traffic.vehicles:
		var d := veh.driver as LaneDriver
		done += d.pieces_done
		standing += 1 if d.speed < 0.1 else 0
		ghosts += 1 if d.ghost else 0
		jumps += d.respawns
	print(
		(
			"SOAK t=%ds autos=%d stuecke=%d stehen=%d geister=%d spruenge=%d nah=%d"
			% [t, traffic.vehicles.size(), done, standing, ghosts, jumps, near]
		)
	)
