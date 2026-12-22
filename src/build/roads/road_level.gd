class_name RoadLevel
extends RefCounted
## Which street a clicked point joins when several lie above each other: only one whose
## height is closer than [constant StreetKind.MIN_GAP] to the height being built at (the
## gap from which crossings pass over or under, too). So a click at ground level above a
## tunnel or below a bridge starts a street of its own. Exception: at ground level the open
## end of a ramp, bridge or tunnel still catches the pointer, to build on from there.

var editor: RoadEditor


## Natural terrain at [param p] (never below the water line).
func terrain(p: Vector2) -> float:
	var f := editor.follow
	if f == null or not f.active:
		return 0.0
	return maxf(f.field.height_at(p.x, p.y), 0.0)


## Node within [param tol] of [param p] that a street [param lift] m above the terrain
## joins; -1 if none.
func node_at(p: Vector2, tol: float, lift: float) -> int:
	var skip := {}
	while true:
		var id := RoadEdit.node_at(editor.map, p, tol, skip)
		if id < 0 or joins(id, lift):
			return id
		skip[id] = true
	return -1


## Nearest street on the level [param lift], like [method RoadEdit.nearest_segment].
func segment_at(p: Vector2, max_d: float, lift: float) -> Dictionary:
	var skip := {}
	while true:
		var hit := RoadEdit.nearest_segment(editor.map, p, max_d, skip)
		if hit.is_empty() or not apart(hit["seg"], hit["pos"], lift):
			return hit
		skip[int(hit["seg"]["id"])] = true
	return {}


## true if a street runs above or below [param p] within [param max_d] without joining.
func passes(p: Vector2, max_d: float, lift: float) -> bool:
	var skip := {}
	while true:
		var hit := RoadEdit.nearest_segment(editor.map, p, max_d, skip)
		if hit.is_empty():
			return false
		if apart(hit["seg"], hit["pos"], lift):
			return true
		skip[int(hit["seg"]["id"])] = true
	return false


## true if a street at [param lift] connects to node [param id].
func joins(id: int, lift: float) -> bool:
	var at: Vector2 = RoadEdit.node_pos(editor.map, id)
	var segs := RoadMove.segments_at(editor.map, id)
	for s: Dictionary in segs:
		if not apart(s, at, lift):
			return true
	return segs.is_empty() or (segs.size() == 1 and absf(lift) < RoadLift.HAND_TOL)


## true if street [param seg] at [param q] is too far above or below [param lift] to join.
func apart(seg: Dictionary, q: Vector2, lift: float) -> bool:
	var y := own_height(seg, q)
	var off := 0.0 if is_nan(y) else y - terrain(q)
	return absf(off - lift) >= StreetKind.MIN_GAP


## Height of a street built off the terrain (by hand, forced kind, bridge or tunnel) at
## [param q]; NAN for one that follows the terrain.
func own_height(seg: Dictionary, q: Vector2) -> float:
	var line := MapGeometry.polyline(seg, MapGeometry.node_index(editor.map))
	var total := SegmentProfile.length(line)
	if not SegmentProfile.valid(seg.get(SegmentProfile.KEY), total):
		return NAN
	var foot := RoadEdit._foot(line, q)
	var j: int = foot[1]
	var s := SegmentProfile.length(line.slice(0, j + 1)) + line[j].distance_to(foot[0])
	var y := SegmentProfile.y_at(seg[SegmentProfile.KEY], s, total)
	var own: bool = seg.get(SegmentProfile.HAND, false) == true or StreetKind.forced_of(seg) != 0
	return y if own or _deep(Vector3(q.x, y, q.y)) else NAN


## Height of node [param id] above the terrain (0 unless its street was raised or lowered).
func lift_of(id: int) -> float:
	var at: Vector2 = RoadEdit.node_pos(editor.map, id)
	for s: Dictionary in RoadMove.segments_at(editor.map, id):
		var y := own_height(s, at)
		if not is_nan(y):
			return y - terrain(at)
	return 0.0


func _deep(p: Vector3) -> bool:
	if editor.plan == null or editor.plan.kind_index == null:
		return false
	var k := editor.plan.kind_index.kind_at(p)
	return k == StreetKind.BRIDGE or k == StreetKind.TUNNEL


## Height above the terrain a street at [param p] really gets: that of the raised or
## lowered street it joins there, otherwise [param lift].
func lift_at(p: Vector2, lift: float) -> float:
	if editor.map == null:
		return lift
	var y := _joined_height(p, lift)
	return lift if is_nan(y) else y - terrain(p)


## Height of the joined raised or lowered street at [param p]; NAN without one.
func _joined_height(p: Vector2, lift: float) -> float:
	var id := node_at(p, RoadEdit.NODE_TOL, lift)
	if id >= 0:
		for s: Dictionary in RoadMove.segments_at(editor.map, id):
			var y := own_height(s, p)
			if not is_nan(y):
				return y
		return NAN
	var hit := segment_at(p, GraphHeights.MAX_DIST, lift)
	return NAN if hit.is_empty() else own_height(hit["seg"], p)


## Street height at end [param p]: the joined street's, otherwise terrain + [param lift].
## [param index] knows the heights of the streets that follow the terrain.
func end_height(p: Vector2, lift: float, index: GraphHeights) -> float:
	var free := terrain(p) + lift
	if editor.map == null:
		return index.height_near(p, free)
	var y := _joined_height(p, lift)
	if not is_nan(y):
		return y
	if node_at(p, RoadEdit.NODE_TOL, lift) < 0:
		if segment_at(p, GraphHeights.MAX_DIST, lift).is_empty():
			return free
	return index.height_near(p, terrain(p))
