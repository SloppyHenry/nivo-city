class_name LaneDriver
extends VehicleDriver
## Driving logic of an AI car on the [LaneNet]: drives piece by piece
## (lane, turn path, lane …), stops at red lights and behind the car ahead,
## brakes before slower turn paths. The [LaneRouter] picks the next lane.
## Interface like [VehicleDriver] (position, facing, brake light, distance).

## Desired speed as a share of the allowed speed.
const CRUISE_FACTOR := Vector2(0.85, 1.0)
## After standing still this long without a traffic light reason, the car jumps to a
## free lane (last deadlock guard, s).
const RESPAWN_TIME := 25.0
## A car reserves the turn path this far before the braking point (m).
const GATE_MARGIN := 3.0
## Lane change: duration (s), minimum distance to the lane end (m), distance to the car ahead from which
## a change pays off (m), and speed share below which the car feels held up.
const SHIFT_TIME := 2.5
const SHIFT_REST := 15.0
const SHIFT_GAP := 20.0
const SHIFT_SLOW := 0.95

var net: LaneNet
var router: LaneRouter
## Current and next piece.
var piece: int = 0
var next_piece: int = -1
## Share of the allowed speed for this car.
var factor: float = 1.0
## Pieces driven (check in the endurance run).
var pieces_done: int = 0
## Target lane of the [LaneRouter] (-1 = none yet).
var goal: int = -1
## Number of emergency jumps (check in the endurance run).
var respawns: int = 0
## true while the car is in the camera view: then no emergency jump.
var watched := false
## Reserved turn path at a node without traffic lights ([JunctionGate]) or -1.
var held: int = -1
## Lane change: old lane and progress 0..1 (1 = no change).
var shift_from: int = -1
var shift_t: float = 1.0
## Distance to the car ahead in the last step (for the wish to change lanes).
var last_gap: float = INF


## Sets net, router, traffic lights and randomness and starts on lane [lane] at [start_s].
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
	shift_t = 1.0
	ghost = false
	cruise = net.pieces[p].speed * factor
	next_piece = router.choose(self, p)


func position() -> Vector2:
	var v := net.point_at(piece, s)
	if shift_t < 1.0:
		var ratio := net.pieces[shift_from].length / maxf(net.pieces[piece].length, 0.01)
		var old := net.point_at(shift_from, s * ratio)
		v = old.lerp(v, smoothstep(0.0, 1.0, shift_t))
	return Vector2(v.x, v.z)


## Does the car want to change to the neighbor lane (held up, neighbor lane exists, enough distance)?
func wants_shift() -> bool:
	var p := net.pieces[piece]
	return (
		p.kind == LaneNet.Kind.LANE
		and p.side >= 0
		and shift_t >= 1.0
		and not ghost
		and last_gap < SHIFT_GAP
		and speed < cruise * SHIFT_SLOW
		and p.length - s > SHIFT_REST
	)


## Changes to the neighbor lane (same share of the distance) and picks the route again.
func shift_to_side() -> void:
	var old := piece
	var side := net.pieces[piece].side
	var ratio := net.pieces[side].length / maxf(net.pieces[old].length, 0.01)
	if held >= 0:
		release_gate()
	piece = side
	s *= ratio
	shift_from = old
	shift_t = 0.0
	next_piece = router.choose(self, side)


func height() -> float:
	return net.point_at(piece, s).y


func heading() -> Vector2:
	return net.heading_at(piece, s)


func display_heading() -> Vector2:
	return net.smooth_heading_at(piece, s)


## Distance of the vehicle front to the stop line (0 in the turn path). With a traffic
## light or zebra the line lies [constant STOP_LINE_BACK] before the lane end.
func distance_to_stop() -> float:
	var p := net.pieces[piece]
	if p.kind != LaneNet.Kind.LANE:
		return 0.0
	return maxf(0.0, _to_line(p))


## Signed distance of the front to the stop line of lane [param p]; negative = past it.
func _to_line(p: LaneNet.Piece) -> float:
	var back := STOP_LINE_BACK if p.light >= 0 or p.cw_in >= 0 else 0.0
	return p.length - back - s - CAR_HALF_LENGTH


## Red stops, yellow stops if the braking distance allows; an occupied crossing ahead
## of me or behind the turn path stops even on green. Never without a traffic light.
## Past the stop line the car clears the junction instead of stopping on the zebra.
func must_stop() -> bool:
	var p := net.pieces[piece]
	if p.kind != LaneNet.Kind.LANE or p.light < 0 or traffic == null or _to_line(p) < -PAST_LINE:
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
	last_gap = lead_gap
	if shift_t < 1.0:
		shift_t = minf(1.0, shift_t + delta / SHIFT_TIME)
	var p := net.pieces[piece]
	var target := cruise
	if next_piece >= 0:
		var slow := net.pieces[next_piece].speed * factor
		var rest := maxf(0.0, p.length - s - CAR_HALF_LENGTH)
		target = minf(target, sqrt(slow * slow + 2.0 * DECEL * rest))
	var stop := must_stop() or _wait_at_junction()
	if stop:
		target = minf(target, sqrt(2.0 * DECEL * distance_to_stop()))
	if lead_gap < QUEUE_GAP:
		ghost = false
	if lead_gap < INF and not ghost:
		target = minf(target, _brake_target(lead_gap))
	braking = target < speed - STOP_EPSILON
	speed = move_toward(speed, target, (ACCEL if target > speed else DECEL) * delta)
	# Coarse steps would otherwise overshoot the minimum gap or the stop line.
	var room := INF
	if lead_gap < INF and not ghost:
		room = maxf(0.0, lead_gap - MIN_GAP)
	if stop and p.kind == LaneNet.Kind.LANE:
		room = minf(room, distance_to_stop())
	var step := speed * delta
	if step > room:
		step = room
		speed = room / maxf(delta, 1e-6)
	s += step
	_count_stuck(delta, stop, lead_gap < QUEUE_GAP)
	_advance(stop)


## Node with an approach without traffic lights: reserve the turn path shortly before the
## stop line; true = wait.
func _wait_at_junction() -> bool:
	var gate := net.gate
	if gate == null or next_piece < 0 or held == next_piece:
		return false
	var p := net.pieces[piece]
	if p.kind != LaneNet.Kind.LANE or not gate.is_gated(next_piece):
		return false
	if distance_to_stop() > speed * speed / (2.0 * DECEL) + GATE_MARGIN:
		return false
	if gate.try_enter(next_piece, id, Time.get_ticks_msec()):
		held = next_piece
		return false
	return true


## Releases the reserved turn path.
func release_gate() -> void:
	if held >= 0 and net != null and net.gate != null:
		net.gate.leave(held, id)
	held = -1


## Standing still without a reason to stop: first ghost (ignores the car ahead, but never
## when [param queued] right behind it), then jump to another lane when unseen.
func _count_stuck(delta: float, stop: bool, queued: bool) -> void:
	if speed < STUCK_SPEED and not stop:
		stuck += delta
		ghost = stuck > STUCK_TIME and not queued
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
