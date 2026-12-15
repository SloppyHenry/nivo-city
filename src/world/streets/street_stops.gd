class_name StreetStops
extends RefCounted
## Stops marked on streets in the map editor ([member MapData.stops]): taxi stands (Rust reads
## them, see `mobil/taxi_marken.rs`) and bus stops, which become a shelter on the sidewalk on the
## right of the marked driving direction. Pure and deterministic.

const KINDS: Array[String] = ["taxi", "bus"]
const BUS_PROP := "bushaltestelle"
## A mark further than this from any street is dropped (m).
const MAX_DIST := 12.0


## The stop {art, x, z, rot} at the street point [param on] (on the roadway line) beside
## [param click]: on the kerb that is nearer to the click; [param dir] = street direction.
static func make(kind: String, on: Vector2, dir: Vector2, click: Vector2) -> Dictionary:
	var right := Vector2(-dir.y, dir.x)
	var d := dir if (click - on).dot(right) >= 0.0 else -dir
	return {
		"art": kind,
		"x": snappedf(on.x, 0.1),
		"z": snappedf(on.y, 0.1),
		"rot": snappedf(rad_to_deg(atan2(d.x, d.y)), 0.1),
	}


## Driving direction of [param stop] (length 1, xz).
static func direction(stop: Dictionary) -> Vector2:
	var yaw := deg_to_rad(float(stop.get("rot", 0.0)))
	return Vector2(sin(yaw), cos(yaw))


## Does [param graph] have marked bus stops? Then they replace the random ones.
static func has_bus(graph: StreetGraph) -> bool:
	for s: Dictionary in graph.stops:
		if str(s.get("art", "")) == "bus":
			return true
	return false


## Shelters for the marked bus stops: on the sidewalk [param beyond] m past the roadway edge,
## lifted by [param lift], facing the road.
static func bus_specs(
	graph: StreetGraph, beyond: float, lift: float
) -> Array[StreetFurniturePlanner.FurnitureSpec]:
	var out: Array[StreetFurniturePlanner.FurnitureSpec] = []
	for stop: Dictionary in graph.stops:
		if str(stop.get("art", "")) != "bus":
			continue
		var at := Vector2(float(stop.get("x", 0.0)), float(stop.get("z", 0.0)))
		var hit := _nearest(graph, at)
		if hit.is_empty():
			continue
		var e: StreetGraph.Edge = graph.edges[int(hit["edge"])]
		var tangent: Array = StreetSpans.frame_at(e, float(hit["s"]), 0.0)
		var t := tangent[1] as Vector3
		var along := 1.0 if Vector2(t.x, t.z).dot(direction(stop)) >= 0.0 else -1.0
		# frame_at's lateral is positive to the left of a→b; the right of the stop's direction.
		var side := -along
		var lateral := StreetGraph.road_half(e.cls) + beyond
		var f: Array = StreetSpans.frame_at(e, float(hit["s"]), side * lateral)
		var spec := StreetFurniturePlanner.FurnitureSpec.new()
		spec.prop = BUS_PROP
		spec.position = (f[0] as Vector3) + Vector3.UP * lift
		spec.facing = -(f[2] as Vector3) * side
		out.append(spec)
	return out


## {edge, s} of the street point nearest to [param p]; empty beyond [constant MAX_DIST].
static func _nearest(graph: StreetGraph, p: Vector2) -> Dictionary:
	var best := {}
	var best_d := MAX_DIST
	for i: int in graph.edges.size():
		var pts := graph.edges[i].points
		var hit := StreetGraph.closest_point_on_polyline(p, pts)
		var q: Vector2 = hit[0]
		if q.distance_to(p) > best_d:
			continue
		best_d = q.distance_to(p)
		var s := 0.0
		var seg: int = hit[1]
		for j: int in seg:
			s += Vector2(pts[j].x, pts[j].z).distance_to(Vector2(pts[j + 1].x, pts[j + 1].z))
		s += Vector2(pts[seg].x, pts[seg].z).distance_to(q)
		best = {"edge": i, "s": s}
	return best
