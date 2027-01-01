class_name NativeTraffic
extends RefCounted
## The Rust part of [VehicleTraffic] ([member VehicleTraffic.sim]): spawning, stepping and
## removing in [code]TrafficSimNative[/code]; GDScript only provides the nodes.

## Up to this distance (m) from the camera wheels, steering and dents are kept current; farther
## than any near model ([member VehicleModels.Model.far_from_m]).
const DETAIL_M := 160.0


## Gives Rust the road surface for posing (in build mode [RoadFeed] does it).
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
	_style(t)
	for c: int in colors:
		var driver := NativeDriver.new(t, t.vehicles.size())
		_attach(t, t.add_driver(driver, VehicleParts.BODY_COLORS[c]))


## Hands the measures and the node of the newest car [param v] to Rust.
static func _attach(t: VehicleTraffic, v: Vehicle) -> void:
	var i := t.vehicles.size() - 1
	if BusModels.is_bus(v.typ):
		t.sim.call(&"set_length", i, BusModels.length_of(v.typ))
	if t.sim.has_method(&"set_build"):
		t.sim.call(&"set_build", i, String(v.typ), VehicleBuild.size(v.model))
	var lamps := VehicleLights.car_lamps(v)
	var beam := VehicleBeamVolumes.volume_local(lamps.y)
	t.sim.call(&"attach", v, beam, VehicleLights.rear_local(v.half_length()), lamps.x)
	if v.body_rear != null:
		t.articulated.append(v)


## Puts the cars of all buildings with bays into the city ([code]stations.rs[/code]): model
## [param keys], their transforms and footprints. Returns the numbers of the new cars.
static func settle(
	t: VehicleTraffic,
	keys: PackedStringArray,
	frames: Array[Transform3D],
	foots: Array[PackedVector2Array]
) -> Array[Callable]:
	var ids: PackedInt64Array = t.sim.call(&"set_stations", keys, frames, foots)
	var out: Array[Callable] = []
	if ids.is_empty():
		return out
	var types := {}
	for b: Dictionary in t.sim.call(&"stations"):
		types[int(b["car"])] = StringName(b["vehicle"])
	for id: int in ids:
		out.append(append.bind(t, Color.WHITE, id, types[id]))
	return out


## The node of car [param id], which Rust has just added as its last one.
static func append(t: VehicleTraffic, paint: Color, id: int, typ: StringName) -> Vehicle:
	t.native_state = t.sim.call(&"state")
	var car := t.add_driver(NativeDriver.new(t, t.vehicles.size()), paint, id, typ)
	_attach(t, car)
	return car


## One step with the levels [param levels]. Rust moves the car nodes; details of the few cars
## close enough to see them follow here.
static func step(t: VehicleTraffic, levels: PackedByteArray, delta: float) -> void:
	var streets := t.road.store() if t.road != null else null
	if streets != null:
		t.road_feed.update(t.sim, streets)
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
		t.sim.call(&"set_on_foot", crowd.call(&"road_players"), delta)
	t.driven_ms += delta * 1000.0
	t.sim.call(&"step", delta, times, occupied, levels, extra, int(t.driven_ms))
	if people:
		crowd.call(&"set_traffic", t.sim.call(&"car_poses"))
	t.native_state = t.sim.call(&"state")
	if DisplayServer.get_name() != "headless":
		CarSignals.of(t).show_flags(t.vehicles, t.sim.call(&"signal_flags"), delta)
	var cam := t._camera()
	var eye := Vector3.ZERO if cam == null else _inside(t) * cam.global_position
	var reach := DETAIL_M
	if cam == null:
		reach = -1.0 if t.headless else INF
	# The build mode city has never shown the lean of the bodies.
	var tilt: PackedFloat32Array = t.sim.call(&"tilts") if streets == null else PackedFloat32Array()
	for i: int in t.sim.call(&"place", t.native_state, tilt, eye, reach) as PackedInt32Array:
		_follow_up(t, i, tilt)
	_drag_rears(t)


## Wheels, lean and dents of car [param i], whose node Rust has already moved.
static func _follow_up(t: VehicleTraffic, i: int, tilt: PackedFloat32Array) -> void:
	var st := t.native_state
	var at := i * t.native_stride
	var v := t.vehicles[i]
	v.steer_angle = st[at + 13]
	v.show_damage(st, at + 14)
	if st[at + 7] < 0.5:
		return
	if is_nan(st[at + 10]):
		v.lean = Vector2.ZERO
		v.apply_pose()
	else:
		# Body on its springs: dives when braking, leans out of curves.
		v.lean = Vector2.ZERO if tilt.is_empty() else Vector2(tilt[i * 2], tilt[i * 2 + 1])
	v.roll()


## Articulated buses drag their rear section, which carries the tail light.
static func _drag_rears(t: VehicleTraffic) -> void:
	for v: Vehicle in t.articulated:
		v.follow_rear()
		var h := v.tail_heading()
		var tail := Transform3D(Basis(Vector3.UP, atan2(h.x, h.y)), v.tail_origin())
		if v.is_inside_tree():
			tail = Transform3D(tail.basis, _inside(t) * tail.origin)
		t.sim.call(&"set_tail", (v.driver as NativeDriver).index, tail)


## From the world into the frame of the traffic node, in which Rust computes.
static func _inside(t: VehicleTraffic) -> Transform3D:
	return t.global_transform.affine_inverse() if t.is_inside_tree() else Transform3D.IDENTITY


## Low beam volumes and tail light spots of all cars, one instance per car in each batch.
static func lights(
	t: VehicleTraffic, volumes: MultiMeshInstance3D, tails: MultiMeshInstance3D
) -> void:
	var frame := tails.global_transform.affine_inverse() * t.global_transform
	t.sim.call(&"lights", t.native_state, volumes.multimesh, tails.multimesh, frame)


## Hands the colours and strengths of the car lights to Rust.
static func _style(t: VehicleTraffic) -> void:
	var data: Array[float] = [VehicleBeamVolumes.ENERGY, VehicleBeamVolumes.OPACITY]
	data.append_array([VehicleLights.PLAIN_ENERGY, VehicleLights.BRAKE_FACTOR])
	data.append(VehicleLights.REAR_OPACITY)
	var strengths := PackedFloat32Array(data)
	t.sim.call(&"style_lights", NeonPalette.HEADLIGHT, NeonPalette.TAILLIGHT, strengths)


## Activity level per car (see [method VehicleTraffic._apply_activity]).
static func grade(t: VehicleTraffic, origin: Vector3) -> PackedByteArray:
	var to := _inside(t)
	var others := to * PackedVector3Array(t.extra_origins)
	var eye := to * origin if origin.is_finite() else origin
	return t.sim.call(&"grade", eye, others, ActivityLevel.NEAR_M)


## Cars in view do not jump to another lane.
static func mark_watched(t: VehicleTraffic, cam: Camera3D) -> void:
	var to := _inside(t)
	var planes: Array[Plane] = []
	for p: Plane in cam.get_frustum():
		planes.append(to * p)
	t.sim.call(&"watch", planes)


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
	t.articulated.erase(vehicle)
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
