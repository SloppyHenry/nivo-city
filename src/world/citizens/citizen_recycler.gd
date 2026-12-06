class_name CitizenRecycler
extends RefCounted
## Keeps the people around the player: the citizens live in a bubble around the camera
## instead of being spread over the whole city. Every [constant EVERY] seconds the people
## farthest away (beyond [constant KEEP_M], with their group) are moved onto sidewalk nodes in a
## ring around the camera, preferably ahead in the direction of travel. So whoever falls behind
## while walking or driving reappears in front. The ring starts outside the close view, so nobody
## pops up right in front of the player. Only with the brains in Rust ([NativeCrowd]).

## Check interval (s).
const EVERY := 0.5
## People beyond this distance (m, also from guests) get moved.
const KEEP_M := 140.0
## Ring of the new start nodes (m).
const RING_MIN := 45.0
const RING_MAX := 110.0
## At most this many leaders per check.
const BATCH := 8
## Moving faster than this (m/s): new spots only ahead (cos of the angle to the direction).
const MOVE_MIN := 1.0
const AHEAD_COS := 0.3

var _wait := 0.0
var _last := Vector3.INF


## One frame; [param origin]: camera position. Returns the number of moved leaders.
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
	var spots := ring_nodes(graph, at, dir)
	if spots.is_empty():
		spots = ring_nodes(graph, at)
	if spots.is_empty():
		return 0
	return _move(s, spots, origin)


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


## The farthest leaders first ([constant BATCH] at most) onto the [param spots].
func _move(s: CitizenSpawner, spots: PackedInt32Array, origin: Vector3) -> int:
	var far: Array[Vector2] = []  # (distance, index)
	for i: int in s.citizens.size():
		var c := s.citizens[i]
		if c.leader != null:
			continue
		var d := ActivityLevel.nearest(c.position, origin, s.extra_origins)
		if d > KEEP_M:
			far.append(Vector2(d, i))
	far.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x > b.x)
	var moved := 0
	for e: Vector2 in far:
		if moved >= BATCH:
			break
		var i := int(e.y)
		var start := spots[(i * 7919 + moved * 104729) % spots.size()]
		if bool(s.crowd.call(&"relocate", i, start)):
			_snap(s, i)
			moved += 1
	return moved


## Transfers the new place of person [param i] and its companions to the nodes at once.
static func _snap(s: CitizenSpawner, i: int) -> void:
	NativeCrowd.advance_one(s, i, 0.0)
	for j: int in s.citizens.size():
		if s.citizens[j].leader == s.citizens[i]:
			NativeCrowd.advance_one(s, j, 0.0)
