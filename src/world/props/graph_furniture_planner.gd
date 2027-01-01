class_name GraphFurniturePlanner
extends RefCounted
## Street furniture on the [StreetGraph]: on both sidewalks of every
## street with a sidewalk, 0.5 m from the curb, display side toward the roadway. Kept free:
## junction areas including the zebra zone, and 3 m around lamps and traffic lights. Density per
## class: main streets like the old core, otherwise like the old suburb. Entrances stay free
## ([DoorClearance]): a piece moves along the sidewalk or is dropped.
## Deterministic via the passed random generator.

## Distance to the edge of the node area (zebra + stop line kept free).
const END_CLEAR := 7.0
## Distance of the furniture from the curb.
const CURB_OFFSET := 0.5
## Benches stand at the outer (building-side) edge, seat toward the roadway: distance of the
## bench center from that edge.
const BENCH_OUTER_INSET := 0.5
const OUTER_PROPS: Array[String] = ["parkbank"]
## Cell size of the blocking point grid (m).
const CELL := 4.0
## Classes with core density.
const DENSE: Array[int] = [StreetGraph.Class.MAIN, StreetGraph.Class.BOULEVARD]
## Size of a piece kept out of door zones (m).
const DOOR_RADIUS := 0.6
## Chance of a traffic sign before a junction, per approach.
const JUNCTION_SIGN_CHANCE := 0.7
## Chance of a street name sign at a junction corner, per span end.
const STREET_NAME_CHANCE := 0.5


## All furniture; [blocked] = lamp and traffic light bases.
static func plan(
	graph: StreetGraph,
	blocked: Array[Vector3],
	rng: RandomNumberGenerator,
	doors: DoorClearance = null
) -> Array[StreetFurniturePlanner.FurnitureSpec]:
	if doors == null:
		doors = DoorClearance.new()
	var grid := _grid(blocked)
	var tables := StreetFurniturePlanner.density_props()
	var out: Array[StreetFurniturePlanner.FurnitureSpec] = []
	var marked := StreetStops.has_bus(graph)
	for sp: StreetSpans.Span in StreetSpans.all(graph):
		var e := graph.edges[sp.edge]
		if StreetGraph.SIDEWALK_WIDTH[e.cls] <= 0.0:
			continue
		var density := (
			StreetFurniturePlanner.Density.DENSE
			if DENSE.has(e.cls)
			else StreetFurniturePlanner.Density.SPARSE
		)
		var table: Dictionary = tables[density]
		for side: float in [-1.0, 1.0]:
			_walk(e, sp, side, [table, marked], grid, doors, rng, out)
		var sign_rng := RandomNumberGenerator.new()
		sign_rng.seed = hash([rng.seed, sp.edge])
		_junction_signs(graph, e, sp, grid, doors, sign_rng, out)
	out = _off_roads(graph, out)
	if marked:
		var lift := StreetMesher.Y_OFFSET + StreetMesher.SIDEWALK_LIFT
		out.append_array(StreetStops.bus_specs(graph, StreetRules.CURB_WIDTH + 1.2, lift))
	return out


## [param list] without pieces on the roadway of another street (skewed junctions, squares).
static func _off_roads(
	graph: StreetGraph, list: Array[StreetFurniturePlanner.FurnitureSpec]
) -> Array[StreetFurniturePlanner.FurnitureSpec]:
	if not ClassDB.class_exists(BuildingSnap.NATIVE):
		return list
	var roads := PackedFloat32Array()
	for e: StreetGraph.Edge in graph.edges:
		var half := StreetGraph.road_half(e.cls)
		for i: int in e.points.size() - 1:
			var a := e.points[i]
			var b := e.points[i + 1]
			roads.append_array([a.x, a.z, b.x, b.z, half])
	var half_size := Vector2.ONE * StreetCover.POST
	return list.filter(
		func(f: StreetFurniturePlanner.FurnitureSpec) -> bool:
			var at := Vector2(f.position.x, f.position.z)
			var feet := ParkPlanner.rect_polygon(Rect2(at - half_size, half_size * 2.0))
			return not BuildingSnap.collides_packed(feet, roads)
	)


## Traffic signs only before real junctions (3+ streets): on the right-hand side of the
## approaching traffic, just before the junction area, the display side facing that traffic.
## Main streets get right of way, the others a stop sign.
static func _junction_signs(
	graph: StreetGraph,
	e: StreetGraph.Edge,
	sp: StreetSpans.Span,
	grid: Dictionary,
	doors: DoorClearance,
	rng: RandomNumberGenerator,
	out: Array[StreetFurniturePlanner.FurnitureSpec]
) -> void:
	if sp.s1 - sp.s0 < 2.0 * END_CLEAR:
		return
	var lift := StreetMesher.Y_OFFSET + StreetMesher.SIDEWALK_LIFT
	var lat := StreetGraph.road_half(e.cls) + StreetRules.CURB_WIDTH + CURB_OFFSET
	# [node, s, side right of the approaching traffic, travel sign]
	for end: Array in [[e.b, sp.s1 - END_CLEAR, -1.0, 1.0], [e.a, sp.s0 + END_CLEAR, 1.0, -1.0]]:
		if graph.degree_of(end[0]) < 3:
			continue
		# Street name sign at the far corner (left of the approaching traffic), close to the
		# junction area, plate along the street.
		if rng.randf() < STREET_NAME_CHANCE:
			var c: Array = StreetSpans.frame_at(e, end[1], -(end[2] as float) * lat)
			var cp: Vector3 = c[0]
			if not _blocked(grid, cp) and not doors.blocks(cp, DOOR_RADIUS):
				var name_spec := StreetFurniturePlanner.FurnitureSpec.new()
				name_spec.prop = "strassenschild"
				name_spec.position = cp + Vector3.UP * lift
				name_spec.facing = c[2] as Vector3
				out.append(name_spec)
		if rng.randf() > JUNCTION_SIGN_CHANCE or e.cls == StreetGraph.Class.PEDESTRIAN:
			continue
		var f: Array = StreetSpans.frame_at(e, end[1], (end[2] as float) * lat)
		var p: Vector3 = f[0]
		if _blocked(grid, p) or doors.blocks(p, DOOR_RADIUS):
			continue
		var spec := StreetFurniturePlanner.FurnitureSpec.new()
		spec.prop = "schild_vorfahrt" if DENSE.has(e.cls) else "schild_stop"
		spec.position = p + Vector3.UP * lift
		spec.facing = -(f[1] as Vector3) * (end[3] as float)
		out.append(spec)


## Eine Gehwegseite ablaufen.
static func _walk(
	e: StreetGraph.Edge,
	sp: StreetSpans.Span,
	side: float,
	table_marked: Array,
	grid: Dictionary,
	doors: DoorClearance,
	rng: RandomNumberGenerator,
	out: Array[StreetFurniturePlanner.FurnitureSpec]
) -> void:
	var lateral := side * (StreetGraph.road_half(e.cls) + StreetRules.CURB_WIDTH + CURB_OFFSET)
	var lift := StreetMesher.Y_OFFSET + StreetMesher.SIDEWALK_LIFT
	var table: Dictionary = table_marked[0]
	var s := sp.s0 + END_CLEAR + rng.randf() * StreetFurniturePlanner.PROP_STEP * 0.5
	while s < sp.s1 - END_CLEAR:
		var prop := _pick(table, rng)
		if prop == "schild":
			# Traffic signs only before junctions ([method _junction_signs]); the draw of
			# the old variant stays so that [param rng] keeps its sequence (sim reference).
			rng.randi_range(0, StreetFurniturePlanner.SIGN_VARIANTS.size() - 1)
			prop = ""
		elif prop == "strassenschild":
			prop = ""  # street name signs at the junction corners, see [method _junction_signs]
		elif prop == MobilView.PROP:
			prop = ""  # real ones only ([MobilView]); the draw stays for the sequence as well
		elif prop == StreetStops.BUS_PROP and table_marked[1]:
			prop = ""  # the map marks its bus stops ([StreetStops])
		var lat := lateral
		if OUTER_PROPS.has(prop):
			lat = side * (StreetGraph.band_half(e.cls) - BENCH_OUTER_INSET)
		var lo := sp.s0 + END_CLEAR
		var hi := sp.s1 - END_CLEAR
		var at_s := func(ds: float) -> Vector3:
			return StreetSpans.frame_at(e, clampf(s + ds, lo, hi), lat)[0]
		var ds := doors.shifted(at_s, DOOR_RADIUS) if prop != "" else 0.0
		var f: Array = StreetSpans.frame_at(e, clampf(s + (0.0 if is_nan(ds) else ds), lo, hi), lat)
		var p: Vector3 = f[0]
		if prop != "" and not is_nan(ds) and not _blocked(grid, p):
			var spec := StreetFurniturePlanner.FurnitureSpec.new()
			spec.prop = prop
			spec.position = p + Vector3.UP * lift
			spec.facing = -(f[2] as Vector3) * side
			out.append(spec)
		s += StreetFurniturePlanner.PROP_STEP


## At most one type per step (the first passed chance wins).
static func _pick(table: Dictionary, rng: RandomNumberGenerator) -> String:
	for prop: String in table:
		if rng.randf() < float(table[prop]):
			return prop
	return ""


## Sperrpunkte in Rasterzellen.
static func _grid(points: Array[Vector3]) -> Dictionary:
	var grid := {}
	for p: Vector3 in points:
		var c := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
		if not grid.has(c):
			grid[c] = [] as Array[Vector3]
		(grid[c] as Array[Vector3]).append(p)
	return grid


## Is [p] closer than [constant StreetFurniturePlanner.LIGHT_CLEARANCE] to a blocking point?
static func _blocked(grid: Dictionary, p: Vector3) -> bool:
	var c := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
	var lim := StreetFurniturePlanner.LIGHT_CLEARANCE
	for dx: int in [-1, 0, 1]:
		for dz: int in [-1, 0, 1]:
			for q: Vector3 in grid.get(c + Vector2i(dx, dz), []):
				if Vector2(q.x - p.x, q.z - p.z).length_squared() < lim * lim:
					return true
	return false
