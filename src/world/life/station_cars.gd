class_name StationCars
extends RefCounted
## Buildings with parking bays (fire station, police …): hands all buildings of the city to
## the Rust traffic, which knows the bays of every model (`station_bays.json`) and drives
## their cars, and shows the gates ([StationGates]). Works on every map; without such a
## building nothing happens.

const NATIVE := &"TrafficSimNative"
const GATES := "StationGates"

## Model key -> bays ([method rules]).
static var _rules: Dictionary[String, Array] = {}


## Bays of model [param key] ("group/model") as in Rust `bay_rules`; empty for most.
static func rules(key: String) -> Array:
	if not _rules.has(key):
		var known := ClassDB.class_exists(NATIVE)
		known = known and ClassDB.class_has_method(NATIVE, &"bay_rules")
		_rules[key] = ClassDB.class_call_static(NATIVE, &"bay_rules", key) if known else []
	return _rules[key]


## Name endings of the gates of model [param key]; they move and stay out of its meshes.
static func gate_names(key: String) -> PackedStringArray:
	var out := PackedStringArray()
	for r: Dictionary in rules(key):
		if not str(r["gate"]).is_empty():
			out.append("_" + str(r["gate"]))
	return out


## Puts the cars of [param placed] into their bays (again), if there are any.
static func attach(life: CityLife, placed: Array[GlbPlacement]) -> void:
	var steps := StepQueue.new()
	attach_in_steps(life, placed, steps)
	steps.finish()


## The same with one car at a time as further [param steps]; all must be done before the traffic
## drives on.
static func attach_in_steps(life: CityLife, placed: Array[GlbPlacement], steps: StepQueue) -> void:
	var traffic := life.vehicles
	if traffic == null or traffic.sim == null or not traffic.sim.has_method(&"set_stations"):
		return
	var sites: Array[GlbPlacement] = []
	for p: GlbPlacement in placed:
		if not rules(p.group + "/" + p.model).is_empty():
			sites.append(p)
	var now := _stamp(sites)
	if str(traffic.get_meta(&"stations", "")) == now:
		return
	traffic.set_meta(&"stations", now)
	_clear(traffic)
	# The stations first: their numbers are the same for everybody who knows the map.
	var keys := PackedStringArray()
	var frames: Array[Transform3D] = []
	var foots: Array[PackedVector2Array] = []
	var known := {}
	for p: GlbPlacement in sites:
		known[p] = true
		keys.append(p.group + "/" + p.model)
		frames.append(p.transform)
		foots.append(p.footprint)
	for p: GlbPlacement in placed:
		if not known.has(p) and p.footprint.size() > 2:
			foots.append(p.footprint)
	for car: Callable in NativeTraffic.settle(traffic, keys, frames, foots):
		steps.add(car)
	if not life.server and not sites.is_empty():
		steps.add(_add_gates.bind(traffic, sites))


static func _add_gates(traffic: VehicleTraffic, sites: Array[GlbPlacement]) -> void:
	var gates := StationGates.new()
	gates.name = GATES
	traffic.add_child(gates)
	gates.setup(traffic, sites)


static func _stamp(sites: Array[GlbPlacement]) -> String:
	var out := PackedStringArray()
	for p: GlbPlacement in sites:
		out.append("%s/%s %s" % [p.group, p.model, p.transform])
	return "|".join(out)


## Takes the cars and gates of an earlier state of the city away.
static func _clear(traffic: VehicleTraffic) -> void:
	for v: Vehicle in traffic.vehicles.duplicate():
		if is_bay_car(v):
			traffic.remove_vehicle(v)
	traffic.sim.call(&"clear_stations")
	var old := traffic.get_node_or_null(NodePath(GATES))
	if old != null:
		traffic.remove_child(old)
		old.queue_free()


## Whether [param v] belongs to a bay (not to the ordinary traffic).
static func is_bay_car(v: Vehicle) -> bool:
	return TrafficFeed.car_id(v) >= first_id()


## Cars of [param traffic] without those of the bays.
static func others(traffic: VehicleTraffic) -> int:
	var n := 0
	for v: Vehicle in traffic.vehicles:
		n += int(not is_bay_car(v))
	return n


static func first_id() -> int:
	if not ClassDB.class_exists(NATIVE):
		return 1 << 30
	return ClassDB.class_get_integer_constant(NATIVE, &"FIRST_BAY_CAR")
