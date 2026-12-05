class_name TestSimTrace
extends RefCounted
## Referenzlauf der Stadtsimulation (Etappe 0 der Rust-Portierung): baut die Server-Stadt
## (Neontal, feste Seeds), rechnet [constant STEPS] Schritte zu [constant DT] s mit voller
## Aktivität und hält alle [constant EVERY] Schritte Autos, Ampeln und Leute fest. Die
## Rust-Simulation muss diesen Verlauf nachrechnen (tests/unit/test_sim_reference.gd).

const STEPS := 600
const DT := 0.1
const EVERY := 50
## Referenzdatei, erzeugt mit tools/dev/messung/sim_reference.gd.
const PATH := "res://tests/data/sim_reference.json"
const MAX_BUILD := 400

## Ob der letzte [method record] den Rust-Verkehr nutzte.
static var used_native := false


## Baut die Stadt unter [param root]; Aufrufer gibt sie mit [code]free()[/code] frei.
static func build_city(root: Node, time: Array) -> ServerCity:
	var city := ServerCity.new()
	root.add_child(city)
	city.build(MapSource.NEONTAL_DIR, func() -> float: return float(time[0]))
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


## Rechnet den Referenzlauf; Rückgabe: Liste der Stichproben.
static func record(root: Node) -> Array:
	var time := [0.0]
	var city := build_city(root, time)
	var life := city.life
	var out: Array = []
	used_native = life.vehicles.sim != null
	for step: int in STEPS + 1:
		if step % EVERY == 0:
			out.append(sample(life))
		if step == STEPS:
			break
		time[0] = float(time[0]) + DT
		life.controller.tick(DT)
		life.vehicles.step(DT)
		for c: Citizen in life.citizens.citizens:
			c.advance(DT)
	MapSource.reset()
	city.free()
	return out


## Zustand jetzt: Autos (Stück, Weg, Tempo), Ampelbilder, Leute (xz).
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
