class_name TestSimTrace
extends RefCounted
## Reference run of the city simulation (step 0 of the Rust port): builds the server city
## (Neontal, fixed seeds), computes [constant STEPS] steps of [constant DT] s at full
## activity and records cars, lights and people every [constant EVERY] steps. The
## Rust simulation has to recompute this course (tests/unit/test_sim_reference.gd).

const STEPS := 600
const DT := 0.1
const EVERY := 50
## Reference file, produced with tools/dev/messung/sim_reference.gd.
const PATH := "res://tests/data/sim_reference.json"
## Linux reference: the engine's own float math (vectors, lerp) is fused into FMA on
## arm64 builds and not on x86_64, so the run drifts apart by the last bit. CI runs Linux.
const PATH_LINUX := "res://tests/data/sim_reference.linux.json"
const MAX_BUILD := 400
## The reference was recorded with this many AI cars; the count now follows the lane length.
const CARS := 150

## Whether the last [method record] used the Rust traffic.
static var used_native := false


## Reference file for this platform.
static func path() -> String:
	return PATH_LINUX if OS.get_name() == "Linux" else PATH


## Builds the city of the map in [param dir] under [param root]; the caller frees it with
## [code]free()[/code]. [param terrain] false: flat, as the reference was recorded.
static func build_city(
	root: Node, time: Array, dir: String = MapSource.NEONTAL_DIR, terrain := true
) -> ServerCity:
	var city := ServerCity.new()
	root.add_child(city)
	city.terrain = terrain
	VehicleTraffic.car_limit = CARS
	city.build(dir, func() -> float: return float(time[0]))
	VehicleTraffic.car_limit = 0
	for _i: int in MAX_BUILD:
		if city.life.pending_units() == 0:
			break
		city.life.finish_step()
	city.set_process(false)
	city.life.set_process(false)
	city.life.vehicles.set_process(false)
	city.life.citizens.set_process(false)
	city.life.controller.set_process(false)
	return city


## Computes the reference run; returns the list of samples.
static func record(root: Node) -> Array:
	var time := [0.0]
	var city := build_city(root, time, MapSource.NEONTAL_DIR, false)
	var life := city.life
	var out: Array = []
	used_native = life.vehicles.sim != null and life.citizens.crowd != null
	for step: int in STEPS + 1:
		if step % EVERY == 0:
			out.append(sample(life))
		if step == STEPS:
			break
		time[0] = float(time[0]) + DT
		life.controller.tick(DT)
		life.vehicles.step(DT)
		life.citizens.step(DT)
	MapSource.reset()
	city.free()
	return out


## State now: cars (piece, distance, speed), light states, people (xz).
static func sample(life: CityLife) -> Dictionary:
	var cars: Array = []
	for i: int in life.vehicles.vehicles.size():
		var st := life.vehicles.lane_state(i)
		cars.append([st[0], snappedf(st[1], 0.001), snappedf(st[2], 0.001)])
	var lights: Array = []
	var layout := life.controller.layout
	for k: int in layout.vehicle_count():
		lights.append(int(life.controller.get_vehicle_signal(k)))
	var people: Array = []
	for c: Citizen in life.citizens.citizens:
		var p := c.brain.position
		people.append([snappedf(p.x, 0.01), snappedf(p.y, 0.01)])
	return {"autos": cars, "ampeln": lights, "leute": people}
