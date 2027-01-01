class_name JunctionGate
extends RefCounted
## Right of way at nodes without traffic lights: a car reserves its turn path before it
## enters the node. If a crossing path is taken, it waits at the stop line (first
## come, first served). Paths from the same lane don't cross (the car ahead handles that),
## paths into the same target lane always do. Pure data, built from the [LaneNet].

## A reservation expires after this time (ms) in case a car never releases it.
const HOLD_MAX_MS := 15000

## Turn path -> crossing turn paths (only nodes with an approach without traffic lights).
var conflicts: Dictionary = {}
## Turn path -> {car id: time of the reservation in ms}.
var _holders: Dictionary = {}


static func build(net: LaneNet) -> JunctionGate:
	var gate := JunctionGate.new()
	var by_group := gated_groups(net)
	if JunctionGateRust.active():
		gate.conflicts = _native(net, by_group)
		gate.add_oncoming(net)
		return gate
	for group: Variant in by_group:
		var links: PackedInt32Array = by_group[group]
		for a: int in links:
			var hits := PackedInt32Array()
			for b: int in links:
				if a != b and crosses(net.pieces[a], net.pieces[b]):
					hits.append(b)
			gate.conflicts[a] = hits
	return gate


## Turn paths per node that has at least one approach without a traffic light. At mixed
## nodes the paths from approaches with lights take part too, otherwise they would cross
## the unregulated ones unprotected.
static func gated_groups(net: LaneNet) -> Dictionary:
	var all := {}
	var unlit := {}
	for i: int in net.pieces.size():
		var p := net.pieces[i]
		if p.kind == LaneNet.Kind.LINK and p.src >= 0:
			var list: PackedInt32Array = all.get(p.group, PackedInt32Array())
			list.append(i)  # value type: append and write back
			all[p.group] = list
			if net.pieces[p.src].light < 0:
				unlit[p.group] = true
	var out := {}
	for group: Variant in unlit:
		out[group] = all[group]
	return out


## Rust version of the loop in [method build] (same hits, same order).
static func _native(net: LaneNet, by_group: Dictionary) -> Dictionary:
	var links := PackedInt32Array()
	var groups := PackedInt32Array()
	for group: Variant in by_group:
		for i: int in by_group[group] as PackedInt32Array:
			links.append(i)
			groups.append(int(group))
	return JunctionGateRust.conflicts(net, links, groups)


## Do two turn paths cross (different origin; same target or the lines intersect)?
static func crosses(a: LaneNet.Piece, b: LaneNet.Piece) -> bool:
	if a.src == b.src:
		return false
	if a.next.size() > 0 and b.next.size() > 0 and a.next[0] == b.next[0]:
		return true
	for i: int in a.points.size() - 1:
		var a0 := Vector2(a.points[i].x, a.points[i].z)
		var a1 := Vector2(a.points[i + 1].x, a.points[i + 1].z)
		for j: int in b.points.size() - 1:
			var b0 := Vector2(b.points[j].x, b.points[j].z)
			var b1 := Vector2(b.points[j + 1].x, b.points[j + 1].z)
			if Geometry2D.segment_intersects_segment(a0, a1, b0, b1) != null:
				return true
	return false


func is_gated(link: int) -> bool:
	return conflicts.has(link)


## Lets oncoming turns at lights exclude each other too, as the Rust traffic does: nose to nose
## in the middle of the junction neither of the two could go on.
func add_oncoming(net: LaneNet) -> void:
	if not JunctionGateRust.active():
		return
	var turns := JunctionGateRust.oncoming(net)
	for link: int in turns:
		if not conflicts.has(link):
			conflicts[link] = turns[link]


## Reserves [param link] for car [param id]; false while a crossing path is taken.
func try_enter(link: int, id: int, now_ms: int) -> bool:
	for c: int in conflicts.get(link, PackedInt32Array()) as PackedInt32Array:
		var holders: Dictionary = _holders.get(c, {})
		for other: int in holders:
			if other != id and now_ms - int(holders[other]) < HOLD_MAX_MS:
				return false
	if not _holders.has(link):
		_holders[link] = {}
	(_holders[link] as Dictionary)[id] = now_ms
	return true


func leave(link: int, id: int) -> void:
	if _holders.has(link):
		(_holders[link] as Dictionary).erase(id)


## Releases all reservations of car [param id] (car removed).
func leave_all(id: int) -> void:
	for link: int in _holders:
		(_holders[link] as Dictionary).erase(id)
