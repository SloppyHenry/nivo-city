class_name NativeTraffic
extends RefCounted
## Der Rust-Teil von [VehicleTraffic] ([member VehicleTraffic.sim]): Spawnen, Schritt und
## Entfernen in [code]TrafficSimNative[/code]; GDScript stellt nur die Nodes.


## Bis zu [param count] Autos in Rust (gleiche Würfe wie [method VehicleTraffic.spawn_lanes]).
static func spawn(t: VehicleTraffic, count: int) -> void:
	var colors: PackedInt32Array = t.sim.call(&"spawn", count, VehicleParts.BODY_COLORS.size())
	t.native_state = t.sim.call(&"state")
	for c: int in colors:
		t.add_driver(NativeDriver.new(t, t.vehicles.size()), VehicleParts.BODY_COLORS[c])


## Ein Schritt mit den Stufen [param levels]; danach Bremslicht, Tempo und Pose der
## gerechneten Autos.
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
	var extra := PackedVector2Array(t.extra_obstacles)
	if t.obstacle != null:
		extra.append(Vector2(t.obstacle.position.x, t.obstacle.position.z))
	t.sim.call(&"step", delta, times, occupied, lv, extra, Time.get_ticks_msec())
	t.native_state = t.sim.call(&"state")
	var st := t.native_state
	var n := t.native_stride
	for i: int in t.vehicles.size():
		var d := t.vehicles[i].driver
		d.speed = st[i * n + 5]
		d.braking = st[i * n + 6] > 0.5
		d.ghost = st[i * n + 8] > 0.5
		if st[i * n + 7] > 0.5:
			t.vehicles[i].apply_pose()


## Autos im Bild springen nicht auf eine andere Spur.
static func mark_watched(t: VehicleTraffic, cam: Camera3D) -> void:
	var seen := PackedByteArray()
	seen.resize(t.vehicles.size())
	for i: int in t.vehicles.size():
		seen[i] = int(cam.is_position_in_frustum(t.vehicles[i].global_position))
	t.sim.call(&"set_watched", seen)


## Entfernt [param vehicle] aus Rust und der Liste; false, wenn es kein Rust-Auto ist.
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
