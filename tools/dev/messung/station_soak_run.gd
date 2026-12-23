extends RefCounted
## The run of `station_soak.gd`, loaded once the autoloads are there.

const DT := 0.1
const LIMIT := 420.0
const JAM := 45.0
const UNITS: Array[StringName] = [&"emg_ambulance", &"emg_fire_truck"]
const NUMBERS: Array[float] = [1.0, 3.0]

## Around the car on its run everything counts as watched up to here (m).
const SEEN := 70.0

var _time := [0.0]
var _life: CityLife
var _homes: Dictionary[Vehicle, Vector3] = {}
var _car: Vehicle = null


func run(root: Node, calls: int) -> void:
	var city := TestSimTrace.build_city(root, _time)
	_life = city.life
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var home := 0
	var worst := 0.0
	var sum := 0.0
	for v: Vehicle in _life.vehicles.vehicles:
		if StationCars.is_bay_car(v):
			_homes[v] = v.position
	for _i: int in 300:
		_step()
	for k: int in calls:
		var at := Vector2(rng.randf_range(-420.0, 420.0), rng.randf_range(-420.0, 420.0))
		var took := _one(k % 2, at)
		print("RUF %d %s nach %s: %.0f s" % [k, UNITS[k % 2], at.round(), took])
		if took > 0.0:
			home += 1
			worst = maxf(worst, took)
			sum += took
	print(
		(
			"WACHENLAUF %d von %d zurück, Mittel %.0f s, längster %.0f s"
			% [home, calls, sum / maxi(home, 1), worst]
		)
	)
	MapSource.reset()
	city.free()


func _step() -> void:
	_time[0] = float(_time[0]) + DT
	_life.controller.tick(DT)
	_life.vehicles.sim.call(&"watch", _view())
	_life.vehicles.step(DT)
	_life.citizens.step(DT)


## Box around the car on its run; nothing at all without one.
func _view() -> Array[Plane]:
	var out: Array[Plane] = []
	var at := _car.position if _car != null else Vector3(0.0, 0.0, 1e6)
	for n: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		out.append(Plane(n, n.dot(at) + SEEN))
	return out


func _is_home(v: Vehicle) -> bool:
	var d := v.position - _homes[v]
	return Vector2(d.x, d.z).length() < 0.3


## Seconds from the call until the car is back in its bay; -1 when it takes too long.
func _one(which: int, at: Vector2) -> float:
	var call := PackedFloat32Array([NUMBERS[which], at.x, at.y])
	var sim := _life.vehicles.sim
	var last := Vector3.INF
	var stands := 0.0
	var scene := 0.0
	var told := false
	var t := 0.0
	_car = null
	while t < LIMIT:
		if scene >= 0.0:
			var units: PackedFloat32Array = sim.call(&"emergency", call)
			scene += DT if units.size() > 3 and units[3] > 0.5 else 0.0
			if scene > 5.0:
				sim.call(&"emergency", PackedFloat32Array())
				print("   am Ort nach %.0f s" % t)
				scene = -1.0
				stands = 0.0
		_step()
		t += DT
		if _car == null:
			for v: Vehicle in _homes:
				if v.typ == UNITS[which] and not _is_home(v):
					_car = v
			continue
		stands = stands + DT if _car.position.distance_to(last) < 0.002 else 0.0
		last = _car.position
		if scene <= 0.0 and scene > -1.0 and fmod(t, 15.0) < DT:
			var st := _life.vehicles.lane_state(_life.vehicles.vehicles.find(_car))
			var goal := Vector2(last.x, last.z).distance_to(at)
			print(
				"   t=%.0f ort=%s ziel=%.0f stück=%d v=%.1f" % [t, last.round(), goal, st[0], st[2]]
			)
		if scene < 0.0 and _is_home(_car):
			return t
		if stands > JAM and not told and scene <= 0.0:
			told = true
			_jam(_car, scene, t)
	sim.call(&"emergency", PackedFloat32Array())
	_car = null
	for _i: int in 3000:
		_step()
	return -1.0


func _jam(car: Vehicle, scene: float, t: float) -> void:
	var traffic := _life.vehicles
	print("STAU t=%.0f einsatz=%s ort=%s" % [t, scene >= 0.0, car.position.round()])
	for i: int in traffic.vehicles.size():
		var v := traffic.vehicles[i]
		var d := car.to_local(v.position)
		if d.length() < 30.0:
			var st := traffic.lane_state(i)
			var near := "   %s vor=%.1f links=%.1f v=%.2f stück=%d s=%.1f %s"
			var same := car.basis.z.dot(v.basis.z)
			print(near % [v.typ, d.z, d.x, st[2], st[0], st[1], "%.1f" % same])
