class_name StreetTunnelProps
extends RefCounted
## Bridge and tunnel lines in the properties of a selected street ([BuildPick]): length of
## bridges and tunnels, and for a street with a tunnel the portal style (Auto → Beton →
## Naturstein → Auto, map key `portal_stil`, [TunnelPortal]).


## Extra rows ([key, value]) for segment [param seg].
static func rows(roads: BuildRoads, seg: Dictionary) -> Array:
	var out: Array = []
	var poly := _poly(roads, seg)
	if poly == null:
		return out
	for kind: int in [StreetKind.BRIDGE, StreetKind.TUNNEL]:
		var l := StreetKind.length_of(poly.kinds, kind)
		if l >= 1.0:
			out.append([StreetKind.NAMES[kind], "%d m" % roundi(l)])
	if _has_tunnel(poly):
		out.append(["Portal", TunnelPortal.NAMES[TunnelPortal.style_of(seg)]])
	return out


## Extra actions ([label, Callable]): the portal style button for a street with a tunnel;
## [param reopen] shows the properties again afterwards.
static func actions(roads: BuildRoads, seg: Dictionary, reopen: Callable) -> Array:
	var poly := _poly(roads, seg)
	if poly == null or not _has_tunnel(poly):
		return []
	var next := (TunnelPortal.style_of(seg) + 1) % TunnelPortal.NAMES.size()
	return [["Portal: " + TunnelPortal.NAMES[next], _set_style.bind(roads, seg, next, reopen)]]


static func _set_style(roads: BuildRoads, seg: Dictionary, style: int, reopen: Callable) -> void:
	var map := roads.editor.map
	var id := int(seg["id"])
	roads.editor.apply(
		"Portalstil",
		func() -> Dictionary:
			var s := RoadEdit.segment_by_id(map, id)
			TunnelPortal.set_style(s, style)
			return {"lines": [MapGeometry.polyline(s, MapGeometry.node_index(map))]}
	)
	reopen.call(RoadEdit.segment_by_id(map, id))


static func _poly(roads: BuildRoads, seg: Dictionary) -> StreetPlanData.Poly:
	var i := roads.editor.map.segments.find(seg)
	for r: StreetPlanData.Poly in roads.editor.plan.roads:
		if r.seg == i:
			return r
	return null


static func _has_tunnel(poly: StreetPlanData.Poly) -> bool:
	return not StreetKind.runs(poly.kinds, StreetKind.TUNNEL).is_empty()
