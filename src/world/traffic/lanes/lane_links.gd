class_name LaneLinks
extends RefCounted
## Abbiegewege des [LaneNet] (E4 S3.3b): In jedem Knoten-Verbund führt jede
## ankommende Spur zu den abgehenden Spuren der anderen Arme (beliebige Winkel,
## Bézier über den Schnittpunkt der Spurrichtungen). Mehrspurig: rechts
## abbiegen nur von der Außenspur, links nur von der Innenspur. Sackgassen und
## Wendehämmer: Wende auf die Gegenspur. Plätze: Ein- und Ausfahrten am Rand
## einer Platz-Ellipse sind über einen Ring gegen den Uhrzeigersinn (Kreisverkehr)
## verbunden.

## Tempo auf Abbiegewegen (m/s); geradeaus gilt das Spurtempo.
const TURN_SPEED := 5.0
## Bis zu diesem Winkel gilt ein Weg als geradeaus (rad).
const STRAIGHT := deg_to_rad(30.0)
## Stützpunkte je Bézier.
const SAMPLES := 10
## Ring-Radius als Anteil der Platz-Halbachsen.
const RING_SCALE := 0.62
## Ringschritt (rad).
const RING_STEP := 0.2
## Abstand, in dem ein Kantenende als Platz-Einfahrt gilt (m über der Halbachse).
const GATE_REACH := 4.0


static func build(
	net: LaneNet, graph: StreetGraph, plan: StreetPlanData, groups: PackedInt32Array
) -> void:
	var gates := _plaza_gates(graph, plan, groups)
	for g: int in net.incoming:
		if gates.has(g):
			continue
		var outs: PackedInt32Array = net.outgoing.get(g, PackedInt32Array())
		for i: int in net.incoming[g]:
			_junction(net, i, outs)
	for plaza: StreetPlanData.Plaza in gates.values().reduce(_unique, []):
		_plaza(net, plaza, gates)
	_close_ends(net)


## Keine Spur endet im Nichts (das Auto spränge sichtbar weg): ohne Nachfolger Wende auf eine
## abgehende Spur desselben Verbunds, möglichst auf derselben Kante.
static func _close_ends(net: LaneNet) -> void:
	for g: int in net.incoming:
		var outs: PackedInt32Array = net.outgoing.get(g, PackedInt32Array())
		for i: int in net.incoming[g]:
			if not net.pieces[i].next.is_empty() or outs.is_empty():
				continue
			var pick := outs[0]
			for o: int in outs:
				if net.pieces[o].edge == net.pieces[i].edge:
					pick = o
					break
			link(net, i, pick, _uturn(net, i, pick))


static func _unique(acc: Array, p: Variant) -> Array:
	if not acc.has(p):
		acc.append(p)
	return acc


## Ankommende Spur [i] an ihre Ausfahrten anschließen.
static func _junction(net: LaneNet, i: int, outs: PackedInt32Array) -> void:
	var lane := net.pieces[i]
	var others := PackedInt32Array()
	var same := PackedInt32Array()
	for o: int in outs:
		if net.pieces[o].edge == lane.edge:
			same.append(o)
		else:
			others.append(o)
	if others.is_empty():
		for o: int in same:
			if net.pieces[o].lane == lane.lane:
				link(net, i, o, _uturn(net, i, o))
		return
	for o: int in others:
		if _lane_ok(net, i, o):
			link(net, i, o, _bezier(net, i, o))
	# Ohne erlaubten Abbiegeweg (z. B. Knick mit nur einem weiteren Arm): gleiche Spur weiter.
	if lane.next.is_empty():
		for o: int in others:
			if net.pieces[o].lane == mini(lane.lane, net.pieces[o].lanes - 1):
				link(net, i, o, _bezier(net, i, o))


## Darf Spur [i] auf Spur [o] wechseln (Spurwahl nach Abbiegerichtung)?
static func _lane_ok(net: LaneNet, i: int, o: int) -> bool:
	var a := net.pieces[i]
	var b := net.pieces[o]
	var turn := turn_angle(net, i, o)
	if a.lanes == 1 and b.lanes == 1:
		return true
	if absf(turn) < STRAIGHT:
		return mini(a.lane, b.lanes - 1) == b.lane
	var outer_a := a.lane == a.lanes - 1
	var outer_b := b.lane == b.lanes - 1
	if turn > 0.0:
		return outer_a and outer_b
	return a.lane == 0 and b.lane == 0


## Vorzeichenbehafteter Abbiegewinkel: positiv = rechts.
static func turn_angle(net: LaneNet, i: int, o: int) -> float:
	var a := net.pieces[i]
	var din := net.heading_at(i, a.length)
	var dout := net.heading_at(o, 0.0)
	return din.angle_to(dout)


## Neues Abbiegestück von [i] nach [o] mit den Punkten [pts].
static func link(net: LaneNet, i: int, o: int, pts: PackedVector3Array) -> void:
	var p := LaneNet.Piece.new()
	p.kind = LaneNet.Kind.LINK
	p.points = pts
	var straight := absf(turn_angle(net, i, o)) < STRAIGHT
	p.speed = minf(net.pieces[i].speed, net.pieces[o].speed) if straight else TURN_SPEED
	p.next = PackedInt32Array([o])
	p.group = net.pieces[i].group
	p.src = i
	var idx := net.add_piece(p)
	var nxt := net.pieces[i].next
	nxt.append(idx)
	net.pieces[i].next = nxt


## Quadratische Bézier über den Schnittpunkt der Spurrichtungen.
static func _bezier(net: LaneNet, i: int, o: int) -> PackedVector3Array:
	var p0 := net.pieces[i].points[net.pieces[i].points.size() - 1]
	var p2 := net.pieces[o].points[0]
	var d0 := net.heading_at(i, net.pieces[i].length)
	var d2 := net.heading_at(o, 0.0)
	var a := Vector2(p0.x, p0.z)
	var b := Vector2(p2.x, p2.z)
	var c := (a + b) * 0.5
	var cross := d0.cross(d2)
	if absf(cross) > 0.05:
		var t := (b - a).cross(d2) / cross
		if t > 0.0 and t < a.distance_to(b) * 2.0:
			c = a + d0 * t
	return _sample(p0, Vector3(c.x, (p0.y + p2.y) * 0.5, c.y), p2)


## Wende: Bogen vor dem Spurende auf die Gegenspur.
static func _uturn(net: LaneNet, i: int, o: int) -> PackedVector3Array:
	var p0 := net.pieces[i].points[net.pieces[i].points.size() - 1]
	var p2 := net.pieces[o].points[0]
	var d := net.heading_at(i, net.pieces[i].length)
	var c := (p0 + p2) * 0.5 + Vector3(d.x, 0.0, d.y) * maxf(4.0, p0.distance_to(p2))
	return _sample(p0, c, p2)


static func _sample(p0: Vector3, c: Vector3, p2: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	for j: int in SAMPLES + 1:
		var t := float(j) / float(SAMPLES)
		var u := 1.0 - t
		out.append(p0 * u * u + c * 2.0 * u * t + p2 * t * t)
	return out


## Platz-Einfahrten: Verbund -> Platz für Kantenenden (Grad 1) am Ellipsenrand.
static func _plaza_gates(
	graph: StreetGraph, plan: StreetPlanData, groups: PackedInt32Array
) -> Dictionary:
	var out := {}
	for n: int in graph.nodes.size():
		if graph.degree_of(n) != 1:
			continue
		for p: StreetPlanData.Plaza in plan.plazas:
			if p.rx <= 0.0:
				continue
			var q := _local(p, graph.nodes[n])
			if (q / Vector2(p.rx + GATE_REACH, p.ry + GATE_REACH)).length() <= 1.0:
				out[groups[n]] = p
	return out


## Punkt im Ellipsen-System des Platzes (xz).
static func _local(p: StreetPlanData.Plaza, w: Vector3) -> Vector2:
	var d := Vector2(w.x - p.center.x, w.z - p.center.z)
	return d.rotated(-deg_to_rad(p.angle_deg))


static func _world(p: StreetPlanData.Plaza, phi: float, y: float) -> Vector3:
	var q := Vector2(cos(phi) * p.rx, sin(phi) * p.ry) * RING_SCALE
	var w := q.rotated(deg_to_rad(p.angle_deg))
	return Vector3(p.center.x + w.x, y, p.center.z + w.y)


## Kreisverkehr: jede Einfahrt zu jeder anderen Ausfahrt (bei nur einer: zurück).
static func _plaza(net: LaneNet, plaza: StreetPlanData.Plaza, gates: Dictionary) -> void:
	var ins := PackedInt32Array()
	var outs := PackedInt32Array()
	for g: int in gates:
		if gates[g] == plaza:
			ins.append_array(net.incoming.get(g, PackedInt32Array()))
			outs.append_array(net.outgoing.get(g, PackedInt32Array()))
	for i: int in ins:
		var any := false
		for o: int in outs:
			if net.pieces[o].edge != net.pieces[i].edge and _ring_lane_ok(net, i, o):
				link(net, i, o, _ring(net, plaza, i, o))
				any = true
		if not any:
			for o: int in outs:
				if (
					net.pieces[o].edge == net.pieces[i].edge
					and net.pieces[o].lane == net.pieces[i].lane
				):
					link(net, i, o, _ring(net, plaza, i, o))


## Im Kreisverkehr: Außenspur zu Außenspur.
static func _ring_lane_ok(net: LaneNet, i: int, o: int) -> bool:
	var a := net.pieces[i]
	var b := net.pieces[o]
	return a.lane == a.lanes - 1 and b.lane == b.lanes - 1


## Ringweg gegen den Uhrzeigersinn (von oben, Rechtsverkehr) von [i] nach [o].
static func _ring(net: LaneNet, plaza: StreetPlanData.Plaza, i: int, o: int) -> PackedVector3Array:
	var p0 := net.pieces[i].points[net.pieces[i].points.size() - 1]
	var p2 := net.pieces[o].points[0]
	var a := _phi(plaza, p0)
	var b := _phi(plaza, p2)
	var sweep := fposmod(a - b, TAU)
	if sweep < 0.3:
		sweep += TAU
	var out := PackedVector3Array([p0])
	var steps := maxi(2, ceili(sweep / RING_STEP))
	for k: int in steps + 1:
		out.append(_world(plaza, a - sweep * float(k) / float(steps), p0.y))
	out.append(p2)
	return out


static func _phi(p: StreetPlanData.Plaza, w: Vector3) -> float:
	var q := _local(p, w)
	return atan2(q.y / p.ry, q.x / p.rx)
