extends SceneTree
## Counts what stands in the way of the built street surfaces of the shipped map: houses,
## furniture, lamps, traffic lights on the roadway or sidewalk, lanes and walkways that
## leave their surface. Compare the numbers before and after a change of the street shapes.
##   godot --headless --path . --script tools/dev/start.gd -- \
##     res://tools/dev/karten/street_obstacles.gd

const PLAN := "res://resources/city/street_plan.json"
const CELL := 8.0
## Half width of a car (m).
const CAR_HALF := 0.9
## Overlap below this (m²) counts as touching.
const TOUCH := 0.25

var _road := {}
var _walk := {}


func _initialize() -> void:
	var basis: PlanBasis = PlanBasis.of(PLAN)
	var graph := basis.graph
	var meshes := StreetMesher.build(graph, basis.plan)
	_index(_road, meshes.asphalt)
	_index(_walk, meshes.sidewalk)
	_index(_walk, meshes.curb)
	var city := CityPlan.plan_fresh(PLAN)
	_houses(city.placements)
	_plants(city.kit, basis.cover())
	_furniture(graph, basis)
	_points("laternen", Array(GraphLampLayout.build(graph).positions))
	var layout := GraphTrafficLayout.build(graph, basis.plan)
	_points("ampeln", Array(layout.vehicle_positions))
	_points("fussampeln", Array(layout.ped_positions))
	_lanes(LaneNet.build(graph, basis.plan, layout))
	_walkways(GraphSidewalks.build(graph, layout).graph)
	quit(0)


func _index(cells: Dictionary, surf: StreetMesher.Surface) -> void:
	for t: int in range(0, surf.indices.size(), 3):
		var tri := PackedVector2Array()
		for k: int in 3:
			var v := surf.verts[surf.indices[t + k]]
			tri.append(Vector2(v.x, v.z))
		if absf((tri[1] - tri[0]).cross(tri[2] - tri[0])) < 1e-6:
			continue
		var lo := (tri[0].min(tri[1]).min(tri[2]) / CELL).floor()
		var hi := (tri[0].max(tri[1]).max(tri[2]) / CELL).floor()
		for x: int in range(int(lo.x), int(hi.x) + 1):
			for y: int in range(int(lo.y), int(hi.y) + 1):
				var key := Vector2i(x, y)
				if not cells.has(key):
					cells[key] = []
				cells[key].append(tri)


static func _on(cells: Dictionary, p: Vector2) -> bool:
	for tri: PackedVector2Array in cells.get(Vector2i((p / CELL).floor()), []):
		if Geometry2D.point_is_inside_triangle(p, tri[0], tri[1], tri[2]):
			return true
	return false


## Overlap (m²) of [param poly] with a surface.
static func _area(cells: Dictionary, poly: PackedVector2Array) -> float:
	var lo := poly[0]
	var hi := poly[0]
	for p: Vector2 in poly:
		lo = lo.min(p)
		hi = hi.max(p)
	var seen := {}
	var sum := 0.0
	for x: int in range(floori(lo.x / CELL), floori(hi.x / CELL) + 1):
		for y: int in range(floori(lo.y / CELL), floori(hi.y / CELL) + 1):
			for tri: PackedVector2Array in cells.get(Vector2i(x, y), []):
				if seen.has(tri):
					continue
				seen[tri] = true
				for part: PackedVector2Array in Geometry2D.intersect_polygons(poly, tri):
					sum += StreetPolygons.area(part)
	return sum


func _houses(list: Array[GlbPlacement]) -> void:
	var road := 0
	var walk := 0
	for p: GlbPlacement in list:
		if p.footprint.size() < 3:
			continue
		var on_road := _area(_road, p.footprint)
		var on_walk := _area(_walk, p.footprint)
		road += int(on_road > TOUCH)
		walk += int(on_walk > TOUCH)
		if on_road > TOUCH or on_walk > TOUCH:
			var at := p.transform.origin
			print(
				(
					"HINDERNIS HAUS %s (%.0f, %.0f) strasse %.1f gehweg %.1f"
					% [p.model, at.x, at.z, on_road, on_walk]
				)
			)
	print("HINDERNIS haeuser=%d auf_strasse=%d auf_gehweg=%d" % [list.size(), road, walk])


## Plants and other kit parts whose trunk stands on the roadway (planted medians excepted).
func _plants(list: Array[GlbPlacement], cover: StreetCover) -> void:
	var road := 0
	for p: GlbPlacement in list:
		if cover.on_road(p.transform.origin, StreetCover.POST):
			road += 1
			var at := p.transform.origin
			print("HINDERNIS PFLANZE %s (%.0f, %.0f)" % [p.model, at.x, at.z])
	print("HINDERNIS bepflanzung=%d auf_strasse=%d" % [list.size(), road])


func _furniture(graph: StreetGraph, basis: PlanBasis) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = CityLife.SEED
	var blocked := GraphLampLayout.build(graph).positions
	blocked.append_array(GraphTrafficLayout.build(graph, basis.plan).vehicle_positions)
	var specs := GraphFurniturePlanner.plan(graph, blocked, rng)
	var road := 0
	for f: StreetFurniturePlanner.FurnitureSpec in specs:
		if basis.cover().on_road(f.position, StreetCover.POST):
			road += 1
			print("HINDERNIS MOEBEL %s (%.0f, %.0f)" % [f.prop, f.position.x, f.position.z])
	print("HINDERNIS moebel=%d auf_strasse=%d" % [specs.size(), road])


func _points(name: String, list: Array) -> void:
	var road := 0
	for p: Vector3 in list:
		road += int(_on(_road, Vector2(p.x, p.z)))
	print("HINDERNIS %s=%d auf_strasse=%d" % [name, list.size(), road])


## Lane points whose car would leave the roadway.
func _lanes(net: LaneNet) -> void:
	var total := 0
	var off := 0
	for piece: LaneNet.Piece in net.pieces:
		for k: int in range(1, piece.points.size()):
			var a := Vector2(piece.points[k - 1].x, piece.points[k - 1].z)
			var b := Vector2(piece.points[k].x, piece.points[k].z)
			var n := (b - a).normalized().orthogonal() * CAR_HALF
			for side: float in [-1.0, 1.0]:
				total += 1
				off += int(not _on(_road, (a + b) * 0.5 + n * side + Vector2(0.003, 0.007)))
	print("HINDERNIS fahrspur_proben=%d neben_strasse=%d" % [total, off])


## Walkway samples (without crossings) that lie on the roadway.
func _walkways(graph: SidewalkGraph) -> void:
	var total := 0
	var road := 0
	for a: int in graph.nodes.size():
		for b: int in graph.neighbors[a]:
			if b < a or graph.crossing_between(a, b) >= 0:
				continue
			var parts := maxi(1, ceili(graph.nodes[a].distance_to(graph.nodes[b])))
			for q: int in parts:
				total += 1
				var p := graph.nodes[a].lerp(graph.nodes[b], (q + 0.5) / parts)
				road += int(_on(_road, p))
	print("HINDERNIS laufweg_proben=%d auf_strasse=%d" % [total, road])
