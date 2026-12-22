class_name NativeTraffic
extends RefCounted
## The Rust part of [VehicleTraffic] ([member VehicleTraffic.sim]): spawning, stepping and
## removing in [code]TrafficSimNative[/code]; GDScript only provides the nodes.


## Gives Rust the road surface for posing (otherwise [method Vehicle.apply_pose] does it).
static func setup_road(t: VehicleTraffic) -> void:
	if t.road == null:
		return
	var merged := t.road.merged_surfaces()
	if not merged.is_empty():
		t.sim.call(&"set_road", merged[0], merged[1], StreetMesher.Y_OFFSET)


## Up to [param count] cars in Rust (same rolls as [method VehicleTraffic.spawn_lanes]).
static func spawn(t: VehicleTraffic, count: int) -> void:
	var colors: PackedInt32Array = t.sim.call(&"spawn", count, VehicleParts.BODY_COLORS.size())
	t.native_state = t.sim.call(&"state")
	for c: int in colors:
		var i := t.vehicles.size()
		var v := t.add_driver(NativeDriver.new(t, i), VehicleParts.BODY_COLORS[c])
		if BusModels.is_bus(v.typ):
			t.sim.call(&"set_length", i, BusModels.length_of(v.typ))
		if t.sim.has_method(&"set_build"):
			t.sim.call(&"set_build", i, String(v.typ), VehicleBuild.size(v.model))


## One step with the levels [param levels]; then brake light, speed and pose of the
## computed cars.
static func step(t: VehicleTraffic, levels: Array[int], delta: float) -> void:
	var lv := PackedByteArray()
	lv.resize(levels.size())
	for i: int in levels.size():
		lv[i] = levels[i]
	var times := PackedFloat64Array()
	var occupied := PackedByteArray()
	var lights := t.lights_controller
	if lights != null:
		times = lights.cycle_times()
		occupied = lights.occupied_crosswalks()
	var extra := t.obstacle_points()
	var crowd: RefCounted = lights.crowd if lights != null else null
	var people := crowd != null and t.sim.has_method(&"set_people")
	if people:
		t.sim.call(&"set_people", crowd.call(&"road_people"))
	t.sim.call(&"step", delta, times, occupied, lv, extra, Time.get_ticks_msec())
	if people:
		crowd.call(&"set_traffic", t.sim.call(&"car_poses"))
	t.native_state = t.sim.call(&"state")
	if DisplayServer.get_name() != "headless":
		CarSignals.of(t).show_flags(t.vehicles, t.sim.call(&"signal_flags"), delta)
	var st := t.native_state
	var n := t.native_stride
	var tilt: PackedFloat32Array = (
		t.sim.call(&"tilts") if t.sim.has_method(&"tilts") else PackedFloat32Array()
	)
	for i: int in t.vehicles.size():
		var d := t.vehicles[i].driver
		d.speed = st[i * n + 5]
		d.braking = st[i * n + 6] > 0.5
		d.ghost = st[i * n + 8] > 0.5
		t.vehicles[i].steer_angle = st[i * n + 13]
		t.vehicles[i].show_damage(st, i * n + 14)
		if st[i * n + 7] < 0.5:
			continue
		var v := t.vehicles[i]
		var y := st[i * n + 10]
		if is_nan(y):
			v.lean = Vector2.ZERO
			v.apply_pose()
		else:
			v.position = Vector3(st[i * n], y, st[i * n + 2])
			v.rotation = Vector3(st[i * n + 11], st[i * n + 9], st[i * n + 12])
			if tilt.size() > i * 2 + 1:
				# Body on its springs: dives when braking, leans out of curves.
				v.lean = Vector2(tilt[i * 2], tilt[i * 2 + 1])
				v.rotation += Vector3(v.lean.x, 0.0, v.lean.y)
		v.roll()
		v.follow_rear()


## Cars in view do not jump to another lane.
static func mark_watched(t: VehicleTraffic, cam: Camera3D) -> void:
	var seen := PackedByteArray()
	seen.resize(t.vehicles.size())
	for i: int in t.vehicles.size():
		seen[i] = int(cam.is_position_in_frustum(t.vehicles[i].global_position))
	t.sim.call(&"set_watched", seen)


## Removes [param vehicle] from Rust and the list; false if it is not a Rust car.
static func remove(t: VehicleTraffic, vehicle: Vehicle) -> bool:
	var native := vehicle.driver as NativeDriver
	if native == null or native.index < 0:
		return false
	var at := native.index
	native.freeze()
	t.sim.call(&"remove", at)
	t.native_state = t.sim.call(&"state")
	t.vehicles.remove_at(at)
	for i: int in range(at, t.vehicles.size()):
		(t.vehicles[i].driver as NativeDriver).index = i
	vehicle.queue_free()
	return true


## Kerbside parked cars (centres x, z) that the Rust cars drive around.
static func set_parked(t: VehicleTraffic, poses: Array[Vector3]) -> void:
	if t == null or t.sim == null:
		return
	var points := PackedVector2Array()
	for p: Vector3 in poses:
		points.append(Vector2(p.x, p.y))
	t.sim.call(&"set_parked", points)
