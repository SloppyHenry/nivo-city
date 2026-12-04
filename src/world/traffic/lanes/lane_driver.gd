class_name LaneDriver
extends VehicleDriver
## Fahrlogik eines KI-Autos auf dem [LaneNet] (E4 S3.3): fährt Stück für Stück
## (Spur, Abbiegeweg, Spur …), hält an roten Ampeln und hinter dem Vordermann,
## bremst vor langsameren Abbiegewegen. Die nächste Spur wählt der [LaneRouter].
## Schnittstelle wie [VehicleDriver] (Position, Blick, Bremslicht, Abstand).

## Wunschtempo als Anteil des erlaubten Tempos.
const CRUISE_FACTOR := Vector2(0.85, 1.0)
## Nach so langem Stillstand ohne Ampelpflicht springt das Auto auf eine
## freie Spur (letzter Deadlock-Schutz, s).
const RESPAWN_TIME := 25.0
## So weit vor dem Bremspunkt reserviert ein Auto den Abbiegeweg (m).
const GATE_MARGIN := 3.0

var net: LaneNet
var router: LaneRouter
## Aktuelles und nächstes Stück.
var piece: int = 0
var next_piece: int = -1
## Anteil des erlaubten Tempos dieses Autos.
var factor: float = 1.0
## Gefahrene Stücke (Prüfung im Dauerlauf).
var pieces_done: int = 0
## Ziel-Spur des [LaneRouter] (-1 = noch keins).
var goal: int = -1
## Zahl der Notsprünge (Prüfung im Dauerlauf).
var respawns: int = 0
## true, solange das Auto im Kamerabild ist: dann kein Notsprung.
var watched := false
## Reservierter Abbiegeweg am Knoten ohne Ampel ([JunctionGate]) oder -1.
var held: int = -1


## Setzt Netz, Router, Ampeln und Zufall und startet auf Spur [lane] bei [start_s].
func setup_lane(
	p_router: LaneRouter,
	p_traffic: TrafficLightController,
	p_rng: RandomNumberGenerator,
	p_id: int,
	lane: int,
	start_s: float
) -> void:
	net = p_router.net
	router = p_router
	traffic = p_traffic
	rng = p_rng
	id = p_id
	factor = rng.randf_range(CRUISE_FACTOR.x, CRUISE_FACTOR.y)
	_enter(lane, start_s)
	speed = cruise


func _enter(p: int, start_s: float) -> void:
	if held >= 0 and held != p:
		release_gate()
	piece = p
	s = start_s
	ghost = false
	cruise = net.pieces[p].speed * factor
	next_piece = router.choose(self, p)


func position() -> Vector2:
	var v := net.point_at(piece, s)
	return Vector2(v.x, v.z)


func height() -> float:
	return net.point_at(piece, s).y


func heading() -> Vector2:
	return net.heading_at(piece, s)


## Abstand der Fahrzeugfront zur Haltelinie am Spurende (0 im Abbiegeweg).
func distance_to_stop() -> float:
	if net.pieces[piece].kind != LaneNet.Kind.LANE:
		return 0.0
	return maxf(0.0, net.pieces[piece].length - s - CAR_HALF_LENGTH)


## Rot hält, Gelb hält, wenn der Bremsweg reicht; ein belegter Überweg vor
## mir oder hinter dem Abbiegeweg hält auch bei Grün. Ohne Ampel nie.
func must_stop() -> bool:
	var p := net.pieces[piece]
	if p.kind != LaneNet.Kind.LANE or p.light < 0 or traffic == null:
		return false
	var light := traffic.get_vehicle_signal(p.light)
	if light == TrafficPhaseModel.Light.RED:
		return true
	var blocked := _occupied(p.cw_in)
	if next_piece >= 0 and not net.pieces[next_piece].next.is_empty():
		blocked = blocked or _occupied(net.pieces[net.pieces[next_piece].next[0]].cw_out)
	if light == TrafficPhaseModel.Light.YELLOW:
		return blocked or distance_to_stop() > speed * speed / (2.0 * DECEL) + YELLOW_SAFETY
	return blocked


func _occupied(cw: int) -> bool:
	return cw >= 0 and cw < traffic.crosswalks.size() and traffic.crosswalks[cw].is_occupied()


func update(delta: float, lead_gap: float) -> void:
	var p := net.pieces[piece]
	var target := cruise
	if next_piece >= 0:
		var slow := net.pieces[next_piece].speed * factor
		var rest := maxf(0.0, p.length - s - CAR_HALF_LENGTH)
		target = minf(target, sqrt(slow * slow + 2.0 * DECEL * rest))
	var stop := must_stop() or _wait_at_junction()
	if stop:
		target = minf(target, sqrt(2.0 * DECEL * distance_to_stop()))
	if lead_gap < INF and not ghost:
		target = minf(target, _brake_target(lead_gap))
	braking = target < speed - STOP_EPSILON
	speed = move_toward(speed, target, (ACCEL if target > speed else DECEL) * delta)
	s += speed * delta
	_count_stuck(delta, stop)
	_advance(stop)


## Knoten ohne Ampel: kurz vor der Haltelinie den Abbiegeweg reservieren; true = warten.
func _wait_at_junction() -> bool:
	var gate := net.gate
	if gate == null or next_piece < 0 or held == next_piece:
		return false
	var p := net.pieces[piece]
	if p.kind != LaneNet.Kind.LANE or p.light >= 0 or not gate.is_gated(next_piece):
		return false
	if distance_to_stop() > speed * speed / (2.0 * DECEL) + GATE_MARGIN:
		return false
	if gate.try_enter(next_piece, id, Time.get_ticks_msec()):
		held = next_piece
		return false
	return true


## Gibt den reservierten Abbiegeweg frei.
func release_gate() -> void:
	if held >= 0 and net != null and net.gate != null:
		net.gate.leave(held, id)
	held = -1


## Stillstand ohne Haltepflicht: erst Geist (ignoriert den Vordermann), dann Sprung.
func _count_stuck(delta: float, stop: bool) -> void:
	if speed < STUCK_SPEED and not stop:
		stuck += delta
		ghost = stuck > STUCK_TIME
		if stuck > RESPAWN_TIME and not watched:
			stuck = 0.0
			respawns += 1
			_enter(router.random_lane(rng), 0.0)
	else:
		stuck = 0.0


func _advance(stop: bool) -> void:
	while s >= net.pieces[piece].length:
		if stop:
			s = net.pieces[piece].length
			return
		if next_piece < 0:
			respawns += 1
			_enter(router.random_lane(rng), 0.0)
			return
		var rest := s - net.pieces[piece].length
		pieces_done += 1
		_enter(next_piece, rest)
