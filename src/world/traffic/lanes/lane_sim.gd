class_name LaneSim
extends RefCounted
## Brücke zur Stadtsimulation in Rust ([code]LaneSimNative[/code], native/rust/src/sim):
## übergibt ein fertig gebautes [LaneNet] samt Router-Zielen. Fehlt die Bibliothek, rechnet
## weiter GDScript.

const NATIVE := &"LaneSimNative"

## Zum Vergleichen in Tests und Messungen abschaltbar.
static var enabled := true
static var _available := ClassDB.class_exists(NATIVE)


static func active() -> bool:
	return enabled and _available


## Rust-Gegenstück zu [param net] (und den Zielen von [param router], falls gegeben);
## null ohne Bibliothek.
static func create(net: LaneNet, router: LaneRouter = null) -> RefCounted:
	if not active():
		return null
	var points: Array[PackedVector3Array] = []
	var kinds := PackedInt32Array()
	var speeds := PackedFloat64Array()
	var next: Array[PackedInt32Array] = []
	var attrs := PackedInt32Array()
	for p: LaneNet.Piece in net.pieces:
		points.append(p.points)
		kinds.append(0 if p.kind == LaneNet.Kind.LANE else 1)
		speeds.append(p.speed)
		next.append(p.next)
		attrs.append_array([p.light, p.cw_in, p.cw_out, p.side, p.src])
	var sim: RefCounted = ClassDB.instantiate(NATIVE)
	sim.call(&"load_net", points, kinds, speeds, next, attrs)
	if router != null:
		sim.call(&"set_goals", router.goals)
	return sim


## Rust-Verkehr ([code]TrafficSimNative[/code]) auf [param router] mit den Ampeln von
## [param traffic]; übernimmt den Stand von [param rng] (der danach in Rust weiterläuft).
static func create_traffic(
	router: LaneRouter, traffic: TrafficLightController, rng: RandomNumberGenerator
) -> RefCounted:
	if not active():
		return null
	var net := router.net
	var points: Array[PackedVector3Array] = []
	var kinds := PackedInt32Array()
	var speeds := PackedFloat64Array()
	var next: Array[PackedInt32Array] = []
	var attrs := PackedInt32Array()
	for p: LaneNet.Piece in net.pieces:
		points.append(p.points)
		kinds.append(0 if p.kind == LaneNet.Kind.LANE else 1)
		speeds.append(p.speed)
		next.append(p.next)
		attrs.append_array([p.light, p.cw_in, p.cw_out, p.side, p.src])
	var sim: RefCounted = ClassDB.instantiate(&"TrafficSimNative")
	sim.call(&"setup", points, kinds, speeds, next, attrs, router.goals, rng.state)
	if traffic != null and traffic.layout != null:
		var t := traffic.timing
		var timing := PackedFloat64Array([t.green, t.yellow, t.all_red])
		var layout := traffic.layout
		var inter := PackedInt32Array(layout.vehicle_intersections)
		sim.call(&"set_lights", inter, PackedInt32Array(layout.vehicle_axes), timing)
	if net.gate != null:
		var links := PackedInt32Array()
		var hits: Array[PackedInt32Array] = []
		for link: int in net.gate.conflicts:
			links.append(link)
			hits.append(net.gate.conflicts[link])
		sim.call(&"set_gate", links, hits)
	return sim
