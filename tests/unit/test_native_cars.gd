extends "res://tests/test_case.gd"
## Tests for the display side of the Rust traffic: car lights and the streets of the build mode.

const STEP: float = 0.1
const COUNT: int = 12
const SEED: int = 6


## World with traffic attached and [constant COUNT] cars.
func _world(seed_value: int) -> Dictionary:
	var controller := TestRealCity.controller()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var root := Node.new()
	var traffic := VehicleTraffic.new()
	root.add_child(traffic)
	traffic.spawn_lanes(COUNT, LaneRouter.create(TestRealCity.lanes(), rng), controller, rng)
	return {"controller": controller, "traffic": traffic, "root": root}


## Rust fills the light batches like the formulas in [VehicleLights] and [VehicleBeamVolumes].
func test_native_lights_sit_in_the_car_frame() -> void:
	var world := _world(SEED)
	var traffic: VehicleTraffic = world["traffic"]
	if traffic.sim != null:
		for _i: int in 30:
			traffic.step(STEP)
		var volumes := VehicleBeamVolumes.new()
		volumes.setup()
		var lights := VehicleLights.new()
		var tails := lights._build_beams()
		lights.free()
		traffic.add_child(volumes)
		traffic.add_child(tails)
		NativeTraffic.lights(traffic, volumes, tails)
		assert_eq(volumes.multimesh.instance_count, traffic.vehicles.size())
		var buffer := volumes.multimesh.buffer
		for i: int in traffic.vehicles.size():
			var car := traffic.vehicles[i]
			var lamps := VehicleLights.car_lamps(car)
			var want := car.transform * VehicleBeamVolumes.volume_local(lamps.y)
			var at := Vector3(buffer[i * 20 + 3], buffer[i * 20 + 7], buffer[i * 20 + 11])
			assert_true(at.distance_to(want.origin) < 0.01, "Lichtkegel neben dem Auto")
			assert_almost_eq(buffer[i * 20 + 19], lamps.x, 0.01)
	(world["root"] as Node).free()
	(world["controller"] as TrafficLightController).free()


## The streets of the build mode reach Rust cell by cell; a rebuilt tile follows.
func test_build_mode_streets_reach_rust() -> void:
	var world := _world(SEED)
	var traffic: VehicleTraffic = world["traffic"]
	if traffic.sim == null:
		return
	var store := RoadStore.new()
	store._ready_flag = true
	var tiles := {}
	for v: Vehicle in traffic.vehicles:
		var c := RoadStore.cell_of(Vector2(v.position.x, v.position.z))
		for k: int in 9:
			_pave(store, c + Vector2i(k % 3 - 1, k / 3 - 1), 0.5)
			tiles[RoadStore.tile_of_cell(c + Vector2i(k % 3 - 1, k / 3 - 1))] = true
	store.flush(tiles.keys())
	for _i: int in 1 + tiles.size() * 16 / RoadFeed.CELLS_PER_FRAME:
		traffic.road_feed.update(traffic.sim, store)
	var car := traffic.vehicles[0]
	assert_almost_eq((traffic.sim.call(&"state") as PackedFloat32Array)[10], 0.5, 0.001)
	for c: Vector2i in store.cells.keys():
		_pave(store, c, 0.75)
	store.flush(
		[RoadStore.tile_of_cell(RoadStore.cell_of(Vector2(car.position.x, car.position.z)))]
	)
	traffic.road_feed.update(traffic.sim, store)
	assert_almost_eq((traffic.sim.call(&"state") as PackedFloat32Array)[10], 0.75, 0.001)
	store.free()
	(world["root"] as Node).free()
	(world["controller"] as TrafficLightController).free()


## Level asphalt at [param y] over cell [param c].
func _pave(store: RoadStore, c: Vector2i, y: float) -> void:
	var surf := StreetMesher.Surface.new()
	var r := RoadStore.cell_rect(c)
	for p: Vector2 in [
		r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)
	]:
		surf.verts.append(Vector3(p.x, y, p.y))
		surf.uvs.append(p)
	surf.indices = PackedInt32Array([0, 1, 2, 0, 2, 3])
	surf.tris = 2
	store.cells[c] = {"Asphalt": surf}
