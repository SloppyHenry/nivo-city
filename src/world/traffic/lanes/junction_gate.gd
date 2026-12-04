class_name JunctionGate
extends RefCounted
## Vorfahrt an Knoten ohne Ampel: Ein Auto reserviert seinen Abbiegeweg, bevor es in den
## Knoten fährt. Ist ein kreuzender Weg belegt, wartet es an der Haltelinie (wer zuerst
## kommt, fährt zuerst). Wege aus derselben Spur kreuzen sich nicht (Vordermann regelt das),
## Wege in dieselbe Zielspur immer. Reine Daten, gebaut aus dem [LaneNet].

## Eine Reservierung verfällt nach dieser Zeit (ms), falls ein Auto sie nie freigibt.
const HOLD_MAX_MS := 15000

## Abbiegeweg -> kreuzende Abbiegewege (nur Knoten ohne Ampel).
var conflicts: Dictionary = {}
## Abbiegeweg -> {Auto-ID: Zeit der Reservierung in ms}.
var _holders: Dictionary = {}


static func build(net: LaneNet) -> JunctionGate:
	var gate := JunctionGate.new()
	var by_group := {}
	for i: int in net.pieces.size():
		var p := net.pieces[i]
		if p.kind == LaneNet.Kind.LINK and p.src >= 0 and net.pieces[p.src].light < 0:
			var list: PackedInt32Array = by_group.get(p.group, PackedInt32Array())
			list.append(i)  # Werttyp: ergänzen und zurückschreiben
			by_group[p.group] = list
	if JunctionGateRust.active():
		gate.conflicts = _native(net, by_group)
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


## Rust-Fassung der Schleife in [method build] (gleiche Treffer, gleiche Reihenfolge).
static func _native(net: LaneNet, by_group: Dictionary) -> Dictionary:
	var links := PackedInt32Array()
	var groups := PackedInt32Array()
	for group: Variant in by_group:
		for i: int in by_group[group] as PackedInt32Array:
			links.append(i)
			groups.append(int(group))
	return JunctionGateRust.conflicts(net, links, groups)


## Kreuzen sich zwei Abbiegewege (verschiedene Herkunft; gleiches Ziel oder Linien schneiden sich)?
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


## Reserviert [param link] für Auto [param id]; false, solange ein kreuzender Weg belegt ist.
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


## Gibt alle Reservierungen von Auto [param id] frei (Auto entfernt).
func leave_all(id: int) -> void:
	for link: int in _holders:
		(_holders[link] as Dictionary).erase(id)
