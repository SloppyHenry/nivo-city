extends RefCounted
## The run of `jam_soak.gd`, loaded once the autoloads are there.

const DT := 0.1
## A car standing this long (s) is told; longer than any red light.
const JAM := 60.0

var _time := [0.0]
var _traffic: VehicleTraffic
var _net: LaneNet
var _lights: TrafficLightController
var _stands: Dictionary[Vehicle, float] = {}
var _told := 0
var _longest := 0.0
## Pairs of cars whose bodies overlap right now, and how many times that began.
var _touching := {}
var _touches := 0


func run(root: Node, minutes: int) -> void:
	var city := TestSimTrace.build_city(root, _time)
	var life := city.life
	_traffic = life.vehicles
	_net = life.router.net
	_lights = life.controller
	var way := 0.0
	var steps := int(minutes * 60 / DT)
	for k: int in steps:
		_time[0] = float(_time[0]) + DT
		life.controller.tick(DT)
		_traffic.sim.call(&"watch", [] as Array[Plane])
		_traffic.step(DT)
		life.citizens.step(DT)
		way += _count(k * DT)
		_count_touches()
		if (k + 1) % 3000 == 0:
			_report((k + 1) * DT, way)
	var last := _stands.values().filter(func(s: float) -> bool: return s > JAM).size()
	print("STAULAUF %d Autos über %d s, längster %.0f s, am Ende %d" % [_told, JAM, _longest, last])
	print("STAULAUF Autos ineinander: %d Mal in %d Minuten" % [_touches, minutes])
	MapSource.reset()
	city.free()


## Standing time per car; returns the metres driven by all in this step.
func _count(t: float) -> float:
	var way := 0.0
	var all: PackedFloat64Array = _traffic.sim.call(&"lane_state")
	for i: int in _traffic.vehicles.size():
		var v := _traffic.vehicles[i]
		if StationCars.is_bay_car(v):
			continue
		var speed: float = all[i * 3 + 2]
		way += speed * DT
		var before: float = _stands.get(v, 0.0)
		_stands[v] = before + DT if speed < 0.05 else 0.0
		_longest = maxf(_longest, _stands[v])
		if before <= JAM and _stands[v] > JAM:
			_told += 1
			_jam(v, t)
	return way


func _report(t: float, way: float) -> void:
	var stand := _stands.values().filter(func(s: float) -> bool: return s > JAM).size()
	var mean := way / maxf(1.0, t * _stands.size())
	print("STAULAUF t=%.0f autos=%d stau=%d tempo=%.2f" % [t, _stands.size(), stand, mean])


func _jam(car: Vehicle, t: float) -> void:
	print("STAU t=%.0f %s ort=%s" % [t, car.typ, car.position.round()])
	var piece: int = _traffic.lane_state(_traffic.vehicles.find(car))[0]
	_way(piece)
	for next: int in _net.pieces[piece].next:
		_way(next)
		for exit: int in _net.pieces[next].next:
			_way(exit)
	for i: int in _traffic.vehicles.size():
		var v := _traffic.vehicles[i]
		var d := car.to_local(v.position)
		if d.length() < 16.0:
			var st := _traffic.lane_state(i)
			var near := "   %s vor=%.1f links=%.1f steht=%.0f stück=%d s=%.1f gleich=%.2f"
			var same := car.basis.z.dot(v.basis.z)
			print(near % [v.typ, d.z, d.x, _stands.get(v, 0.0), st[0], st[1], same])


## What a piece of the way waits for: light, people on its crossings, conflicting paths.
func _way(i: int) -> void:
	var p := _net.pieces[i]
	var people := []
	var walks := _lights.occupied_crosswalks()
	for walk: int in [p.cw_in, p.cw_out]:
		people.append(walks[walk] if walk >= 0 else -1)
	var hits: int = (_net.gate.conflicts.get(i, PackedInt32Array()) as PackedInt32Array).size()
	print("   weg=%d länge=%.1f ampel=%d leute=%s kreuzt=%d" % [i, p.length, p.light, people, hits])


## Counts pairs that start to overlap (centres closer than a car's width).
func _count_touches() -> void:
	var now := {}
	var cars := _traffic.vehicles
	for i: int in cars.size():
		for j: int in range(i + 1, cars.size()):
			if cars[i].position.distance_squared_to(cars[j].position) < 1.8 * 1.8:
				now[Vector2i(i, j)] = true
	for pair: Vector2i in now:
		_touches += 0 if _touching.has(pair) else 1
	_touching = now
