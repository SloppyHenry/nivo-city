class_name AmpelCheck
extends RefCounted
## Measures a layout's vehicle lights on the real housing mesh: pole base from
## the lowest vertices, signal head from the offset of the red light. So it works
## for every traffic light model. Used by tests and `tools/dev/karten/ampel_check.gd`.

## Allowed deviation of the arm from the right angle to the roadway axis (°).
const ANGLE_TOLERANCE := 5.0
## Height below which vertices count toward the pole base.
const FOOT_Y := 0.05
## Minimum dot product between display side and the opposite traffic direction.
const FACING_DOT := 0.99


## Pole base in model space: center of the bounding box of all vertices at ground level.
static func mast_foot(mesh: ArrayMesh) -> Vector3:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for s: int in mesh.get_surface_count():
		var verts: PackedVector3Array = mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		for v: Vector3 in verts:
			if v.y < FOOT_Y:
				lo = lo.min(Vector2(v.x, v.z))
				hi = hi.max(Vector2(v.x, v.z))
	var mid := (lo + hi) * 0.5
	return Vector3(mid.x, 0.0, mid.y)


## Measurements of traffic light [k]: "angle" (arm to roadway axis, 0..90°), "lamp"
## and "mast" (lateral position right of the roadway center), "half", "facing".
static func measure(graph: StreetGraph, layout: TrafficLayout, k: int) -> Dictionary:
	var into := layout.vehicle_dirs[k]
	var right := TrafficLayout.right_of(into).normalized()
	var half := StreetGraph.road_half(graph.edges[layout.vehicle_edges[k]].cls)
	var p := layout.vehicle_positions[k]
	var centre := p - right * TrafficLayout.mast_side(half)
	var placement := TrafficLightAssets.glb_placement(p, -into)
	var mast: Vector3 = placement * mast_foot(TrafficLightAssets.housing_mesh("vehicle"))
	var lamp: Vector3 = placement * TrafficLightAssets.lamp_offsets("vehicle")[0]
	var arm := Vector2(lamp.x - mast.x, lamp.z - mast.z).normalized()
	var along := absf(arm.dot(Vector2(into.x, into.z).normalized()))
	var shown := (placement.basis * Vector3.FORWARD).normalized()
	return {
		"angle": rad_to_deg(acos(clampf(along, 0.0, 1.0))),
		"lamp": (lamp - centre).dot(right),
		"mast": (mast - centre).dot(right),
		"half": half,
		"facing": shown.dot(-into.normalized()),
	}


## Errors of traffic light [k] as short codes; empty = correct.
static func faults(graph: StreetGraph, layout: TrafficLayout, k: int) -> PackedStringArray:
	var m := measure(graph, layout, k)
	var out := PackedStringArray()
	if m["angle"] < 90.0 - ANGLE_TOLERANCE:
		out.append("winkel")
	if m["lamp"] <= 0.0 or m["lamp"] > m["half"]:
		out.append("licht_nicht_ueber_spur")
	if m["mast"] <= m["half"]:
		out.append("mast_auf_fahrbahn")
	if m["facing"] < FACING_DOT:
		out.append("blickrichtung")
	return out


## Vehicle lights whose pole stands on the roadway of any street.
static func masts_on_any_road(graph: StreetGraph, layout: TrafficLayout) -> PackedInt32Array:
	var out := PackedInt32Array()
	var foot := mast_foot(TrafficLightAssets.housing_mesh("vehicle"))
	for k: int in layout.vehicle_count():
		var into := layout.vehicle_dirs[k]
		var p := TrafficLightAssets.glb_placement(layout.vehicle_positions[k], -into) * foot
		if _on_road(graph, p):
			out.append(k)
	return out


static func _on_road(graph: StreetGraph, p: Vector3) -> bool:
	var q := Vector2(p.x, p.z)
	for e: StreetGraph.Edge in graph.edges:
		var half := StreetGraph.road_half(e.cls)
		for j: int in range(1, e.points.size()):
			var a := Vector2(e.points[j - 1].x, e.points[j - 1].z)
			var b := Vector2(e.points[j].x, e.points[j].z)
			if q.distance_to(Geometry2D.get_closest_point_to_segment(q, a, b)) < half - 0.05:
				return true
	return false
