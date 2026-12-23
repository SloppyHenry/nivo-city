class_name CitizenRecycler
extends RefCounted
## Keeps the right number of people around the player, as games do with population
## density per area and hour. Every [constant EVERY] seconds the crowd sim says how many
## people belong within [constant KEEP_M] of the camera (its budget from the buildings,
## places and time of day, see crowd_budget.rs) and how many are there. Too many: people
## out of sight are parked (invisible, not simulated). Too few: parked people, or people
## far away, appear on sidewalk nodes in a ring around the camera, preferably ahead in the
## direction of travel, but only where the camera does not see it (outside the view or
## behind a building, [SightBlockers]). Only with the brains in Rust ([NativeCrowd]).

## Check interval (s).
const EVERY := 0.5
## Budget radius; people beyond this distance (m, also from guests) are the reserve.
const KEEP_M := 140.0
## Ring of the new start nodes (m).
const RING_MIN := 45.0
const RING_MAX := 110.0
## The same around a guest (dedicated server): their view is not known, so people appear only
## where they are too small to notice.
const GUEST_RING := Vector2(80.0, 135.0)
## Open venues this near (m) are kept supplied with people in front, at most so many
## venues per check; nearer than [constant BESIDE_M] nobody is put there directly, seen or not.
const VENUES_M := 80.0
const VENUES := 2
const BESIDE_M := 15.0
## The budget of the crowd sim is meant for this many people; fewer (density setting)
## scale it down.
const BUDGET_PEOPLE := 320
## At most this many leaders per check.
const BATCH := 8
## Leeway around the budget (share and people) before anybody is moved.
const SLACK := 0.15
const SLACK_MIN := 3
## Moving faster than this (m/s): new spots only ahead (cos of the angle to the direction).
const MOVE_MIN := 1.0
const AHEAD_COS := 0.3
## People further than this (m) from the camera are too small to notice popping up.
const NOTICE_M := 120.0
## Height (m) of a person's middle, for the view test.
const BODY_Y := 1.0
## Spots inside the view tested per check for being hidden behind a building.
const SIGHT_TESTS := 24

## The camera; null (tests, server): nothing is seen.
var camera: Camera3D = null
## Buildings that hide what is behind them; null: none.
var sight: SightBlockers = null
var _wait := 0.0
var _last := Vector3.INF
## The guest whose surroundings are looked at next.
var _guest := 0


## One frame; [param origin]: camera position. Returns the number of leaders brought in
## (positive) or parked (negative).
func process(s: CitizenSpawner, graph: SidewalkGraph, origin: Vector3, delta: float) -> int:
	_wait -= delta
	if _wait > 0.0 or s.crowd == null or graph == null or s.citizens.is_empty():
		return 0
	var dir := Vector2.ZERO
	if _last != Vector3.INF:
		var v := Vector2(origin.x - _last.x, origin.z - _last.z) / maxf(EVERY - _wait, EVERY)
		if v.length() > MOVE_MIN:
			dir = v.normalized()
	_last = origin
	_wait = EVERY
	var at := Vector2(origin.x, origin.z)
	var b: Vector2i = s.crowd.call(&"budget", at, KEEP_M)
	var people := s.citizens.size() if s.wanted < 0 else s.wanted
	b.x = roundi(b.x * minf(1.0, people / float(BUDGET_PEOPLE)))
	var leeway := maxi(SLACK_MIN, roundi(b.x * SLACK))
	if b.y > b.x + leeway:
		return -_park(s, origin, b.y - b.x)
	_supply_venues(s, _hidden(graph, origin, ring_nodes(graph, at)), origin)
	if b.y >= b.x - leeway:
		return 0
	var spots := _hidden(graph, origin, ring_nodes(graph, at, dir))
	if spots.is_empty():
		spots = _hidden(graph, origin, ring_nodes(graph, at))
	if spots.is_empty():
		return 0
	return _bring(s, spots, origin, b.x - b.y)


## The dedicated server's share: people far from all guests appear around one guest after
## the other where too few are. Nobody is parked (far from everybody they sleep anyway).
func process_guests(s: CitizenSpawner, graph: SidewalkGraph) -> int:
	if s.crowd == null or graph == null or s.extra_origins.is_empty():
		return 0
	_guest = (_guest + 1) % s.extra_origins.size()
	var origin := s.extra_origins[_guest]
	var at := Vector2(origin.x, origin.z)
	var spots := guest_nodes(graph, at, s.extra_origins)
	var b: Vector2i = s.crowd.call(&"budget", at, KEEP_M)
	b.x = roundi(b.x * minf(1.0, s.citizens.size() / float(BUDGET_PEOPLE)))
	var leeway := maxi(SLACK_MIN, roundi(b.x * SLACK))
	if b.y <= b.x + leeway:
		_supply_venues(s, spots, origin)
	if b.y >= b.x - leeway:
		return 0
	return 0 if spots.is_empty() else _bring(s, spots, origin, b.x - b.y)


## Sidewalk nodes in the ring around the guest at [param at], not too near any of [param all].
static func guest_nodes(graph: SidewalkGraph, at: Vector2, all: Array[Vector3]) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i: int in graph.nodes.size():
		var p := graph.nodes[i]
		if p.distance_to(at) > GUEST_RING.y:
			continue
		var near := func(o: Vector3) -> bool: return Vector2(o.x, o.z).distance_to(p) < GUEST_RING.x
		if not all.any(near):
			out.append(i)
	return out


## Indices of the sidewalk nodes in the ring around [param at]; with [param dir] only ahead.
static func ring_nodes(
	graph: SidewalkGraph, at: Vector2, dir: Vector2 = Vector2.ZERO
) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i: int in graph.nodes.size():
		var off := graph.nodes[i] - at
		var d := off.length()
		if d < RING_MIN or d > RING_MAX:
			continue
		if dir != Vector2.ZERO and off.dot(dir) < d * AHEAD_COS:
			continue
		out.append(i)
	return out


## Does the camera see a person standing at [param at] (xz)?
func sees(at: Vector2) -> bool:
	if camera == null or not is_instance_valid(camera) or not camera.is_inside_tree():
		return false
	var eye := camera.global_position
	var head := Vector3(at.x, BODY_Y, at.y)
	if Vector2(eye.x, eye.z).distance_to(at) > NOTICE_M:
		return false
	if not camera.is_position_in_frustum(head):
		return false
	return sight == null or not sight.blocked(Vector2(eye.x, eye.z), at)


## The [param nodes] the camera does not see: all outside the view, and up to
## [constant SIGHT_TESTS] inside it that a building hides.
func _hidden(graph: SidewalkGraph, origin: Vector3, nodes: PackedInt32Array) -> PackedInt32Array:
	if camera == null:
		return nodes
	var out := PackedInt32Array()
	var tests := 0
	for n: int in nodes:
		var p := graph.nodes[n]
		var head := Vector3(p.x, BODY_Y, p.y)
		if not camera.is_position_in_frustum(head):
			out.append(n)
		elif sight != null and tests < SIGHT_TESTS:
			tests += 1
			if sight.blocked(Vector2(origin.x, origin.z), p):
				out.append(n)
	return out


## Parks up to [param excess] people out of sight, the farthest first.
func _park(s: CitizenSpawner, origin: Vector3, excess: int) -> int:
	# Also people inside a building (invisible): they simply stay in.
	var flags: PackedByteArray = s.crowd.call(&"parked")
	var near: Array[Vector2] = []  # (distance, index)
	for i: int in s.citizens.size():
		var c := s.citizens[i]
		if c.leader != null or (i < flags.size() and flags[i] == 1):
			continue
		var d := origin.distance_to(Vector3(c.position.x, origin.y, c.position.z))
		if d <= KEEP_M and not _near_guest(s, c.position):
			near.append(Vector2(d, i))
	near.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x > b.x)
	var parked := 0
	for e: Vector2 in near:
		if parked >= mini(BATCH, excess):
			break
		var c := s.citizens[int(e.y)]
		if c.visible and sees(Vector2(c.position.x, c.position.z)):
			continue
		if bool(s.crowd.call(&"park", int(e.y))):
			parked += 1
	return parked


## Brings up to [param need] people onto the [param spots]: parked ones first, then the
## farthest away.
func _bring(s: CitizenSpawner, spots: PackedInt32Array, origin: Vector3, need: int) -> int:
	var moved := 0
	for i: int in _spare(s, origin):
		if moved >= mini(BATCH, need):
			break
		var start: int = s.crowd.call(&"pick_spot", spots)
		if bool(s.crowd.call(&"relocate", i, start)):
			_snap(s, i)
			moved += 1
	return moved


## Puts people in front of the open venues around [param origin] that are short of them:
## at once where nobody looks, otherwise out of the door or from one of the [param spots].
func _supply_venues(s: CitizenSpawner, spots: PackedInt32Array, origin: Vector3) -> void:
	var at := Vector2(origin.x, origin.z)
	var short: PackedFloat32Array = s.crowd.call(&"short_venues", at, VENUES_M)
	if short.is_empty() or spots.is_empty():
		return
	var spare := _spare(s, origin)
	var supplied := 0
	for v: int in short.size() / 3:
		if supplied >= VENUES:
			break
		var spot := Vector2(short[v * 3 + 1], short[v * 3 + 2])
		var seen := camera == null or spot.distance_to(at) < BESIDE_M or sees(spot)
		var from: int = s.crowd.call(&"pick_spot", spots)
		for k: int in spare.size():  # residents and people on a crossing refuse
			if bool(s.crowd.call(&"bring_guest", spare[k], int(short[v * 3]), from, seen)):
				_snap(s, spare[k])
				spare.remove_at(k)
				supplied += 1
				break


## Leaders to bring in: the parked ones first, then the farthest away.
func _spare(s: CitizenSpawner, origin: Vector3) -> PackedInt32Array:
	var flags: PackedByteArray = s.crowd.call(&"parked")
	var spare: Array[Vector2] = []  # (rank, index); parked rank above every distance
	for i: int in s.citizens.size():
		var c := s.citizens[i]
		if c.leader != null:
			continue
		if i < flags.size() and flags[i] == 1:
			spare.append(Vector2(INF, i))
			continue
		var d := ActivityLevel.nearest(c.position, origin, s.extra_origins)
		if d > KEEP_M:
			spare.append(Vector2(d, i))
	spare.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x > b.x)
	var out := PackedInt32Array()
	for e: Vector2 in spare:
		out.append(int(e.y))
	return out


## Near a guest (multiplayer): people there stay, the guest sees them.
static func _near_guest(s: CitizenSpawner, at: Vector3) -> bool:
	for o: Vector3 in s.extra_origins:
		if Vector2(o.x - at.x, o.z - at.z).length() <= KEEP_M:
			return true
	return false


## Transfers the new place of person [param i] and its companions to the nodes at once.
static func _snap(s: CitizenSpawner, i: int) -> void:
	NativeCrowd.advance_one(s, i, 0.0)
	for j: int in s.citizens.size():
		if s.citizens[j].leader == s.citizens[i]:
			NativeCrowd.advance_one(s, j, 0.0)
