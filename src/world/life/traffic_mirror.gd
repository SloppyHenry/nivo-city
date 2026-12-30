class_name TrafficMirror
extends Node
## Guest in multiplayer: shows cars and people as the server computes them
## (docs/multiplayer/TRAFFIC_SYNC.md). Only the first message switches off the own simulation;
## in between every figure glides from the shown to the new state.

## Shortest and longest glide time between two states of a figure (s).
const SPAN_MIN := 0.1
const SPAN_MAX := 1.5
## Visible this long without an update (s): people only come from nearby, cars from afar too.
const PERSON_KEEP := 1.0
const CAR_KEEP := 3.0

var life: CityLife
## true from the first state from the server.
var active: bool = false
var _now: float = 0.0
## Je Kennnummer: {from: Vector4, to: Vector4, age, span, seen}.
var _cars: Dictionary[int, Dictionary] = {}
var _people: Dictionary[int, Dictionary] = {}
var _car_nodes: Dictionary[int, Vehicle] = {}
var _car_count: int = -1
## Signal byte per car id from the last state (horn, hazard lights, blue light).
var _car_flags: Dictionary = {}
## Cars players have taken over ([TakenTraffic]): not here either until the server shows them.
var _taken: Dictionary[int, bool] = {}
## Runaway dogs by person from the last state: {id: Vector2}.
var _dogs: Dictionary = {}


func setup(p_life: CityLife) -> void:
	life = p_life


## New state (Base64 from `verkehr`).
func receive(text: String) -> void:
	var state := TrafficCodec.unpack(TrafficCodec.from_text(text))
	if state.is_empty():
		return
	active = true
	_merge(_cars, state["autos"])
	_follow_taken(state["weg"], state["autos"])
	_car_flags = state["autoflags"]
	_merge(_people, state["leute"])
	for id: int in state["leute"]:
		var e := _people[id]
		e["base"] = float(state["hoehen"].get(id, 0.0))
		if not e.has("y"):
			e["y"] = e["base"]
	_dogs = state["hunde"]


## Cars [param gone] leave this traffic, the ones back in [param cars] return to it.
func _follow_taken(gone: PackedInt32Array, cars: Dictionary) -> void:
	if not is_instance_valid(life) or life.vehicles == null:
		return
	for id: int in gone:
		_taken[id] = true
		_cars.erase(id)
		TakenTraffic.drop(life.vehicles, id)
		_car_count = -1
	for id: int in _taken.keys():
		if cars.has(id) and TakenTraffic.restore(life.vehicles, id):
			_taken.erase(id)
			_car_count = -1


func _merge(into: Dictionary[int, Dictionary], fresh: Dictionary) -> void:
	for id: int in fresh:
		var next: Vector4 = fresh[id]
		var old: Dictionary = into.get(id, {})
		if old.is_empty():
			into[id] = {"from": next, "to": next, "age": 0.0, "span": SPAN_MIN, "seen": _now}
			continue
		var span := clampf(_now - float(old["seen"]), SPAN_MIN, SPAN_MAX)
		into[id] = {"from": _shown(old), "to": next, "age": 0.0, "span": span, "seen": _now}
		if old.has("y"):
			into[id]["y"] = old["y"]


## Shown state: between from and to by age (facing via the short way round).
static func _shown(e: Dictionary) -> Vector4:
	var t := clampf(float(e["age"]) / float(e["span"]), 0.0, 1.0)
	var a: Vector4 = e["from"]
	var b: Vector4 = e["to"]
	return a.lerp(b, t)


func _process(delta: float) -> void:
	if not active or not is_instance_valid(life):
		return
	_now += delta
	if life.vehicles != null:
		life.vehicles.mirrored = true
		_show_cars(delta)
	if life.citizens != null:
		life.citizens.mirrored = true
		_show_people(delta)


func _show_cars(delta: float) -> void:
	var list := life.vehicles.vehicles
	if list.size() != _car_count:
		_car_count = list.size()
		_car_nodes.clear()
		for v: Vehicle in list:
			_car_nodes[TrafficFeed.car_id(v)] = v
	for id: int in _car_nodes:
		var v := _car_nodes[id]
		if not is_instance_valid(v):
			continue
		var e: Dictionary = _cars.get(id, {})
		v.visible = not e.is_empty() and _now - float(e["seen"]) <= CAR_KEEP
		if not v.visible:
			continue
		e["age"] = float(e["age"]) + delta
		var s := _shown(e)
		var to: Vector4 = e["to"]
		var from: Vector4 = e["from"]
		var yaw := lerp_angle(from.w, to.w, minf(1.0, float(e["age"]) / float(e["span"])))
		v.lean = Vector2.ZERO
		v.place(Vector2(s.x, s.z), yaw, s.y)
		v.roll(true)
		v.follow_rear()
	var flags := PackedByteArray()
	for v: Vehicle in list:
		flags.append(int(_car_flags.get(TrafficFeed.car_id(v), 0)))
	CarSignals.of(life.vehicles).show_flags(list, flags, delta)


func _show_people(delta: float) -> void:
	var list := life.citizens.citizens
	for i: int in list.size():
		var c := list[i]
		c.process_mode = Node.PROCESS_MODE_DISABLED
		var e: Dictionary = _people.get(i, {})
		c.visible = not e.is_empty() and _now - float(e["seen"]) <= PERSON_KEEP
		if not c.visible:
			continue
		var left := maxf(float(e["span"]) - float(e["age"]), delta)
		e["y"] = lerpf(float(e["y"]), float(e["base"]), delta / left)
		e["age"] = float(e["age"]) + delta
		var s := _shown(e)
		var to: Vector4 = e["to"]
		var from: Vector4 = e["from"]
		var yaw := lerp_angle(from.z, to.z, minf(1.0, float(e["age"]) / float(e["span"])))
		if c.dog != null:
			c.dog.mirror_loose(_dogs.get(i, Vector2.INF), delta)
		c.mirror(delta, Vector2(s.x, s.y), yaw, int(to.w), float(e["y"]))
