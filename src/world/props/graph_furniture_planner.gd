class_name GraphFurniturePlanner
extends RefCounted
## Street furniture on the [StreetGraph]: on both sidewalks of every
## street with a sidewalk, 0.5 m from the curb, display side toward the roadway. Kept free:
## junction areas including the zebra zone, and 3 m around lamps and traffic lights. Density per
## class: main streets like the old core, otherwise like the old suburb.
## Deterministic via the passed random generator.

## Distance to the edge of the node area (zebra + stop line kept free).
const END_CLEAR := 7.0
## Distance of the furniture from the curb.
const CURB_OFFSET := 0.5
## Cell size of the blocking point grid (m).
const CELL := 4.0
## Classes with core density.
const DENSE: Array[int] = [StreetGraph.Class.MAIN, StreetGraph.Class.BOULEVARD]


## All furniture; [blocked] = lamp and traffic light bases.
static func plan(
	graph: StreetGraph, blocked: Array[Vector3], rng: RandomNumberGenerator
) -> Array[StreetFurniturePlanner.FurnitureSpec]:
	var grid := _grid(blocked)
	var tables := StreetFurniturePlanner.density_props()
	var out: Array[StreetFurniturePlanner.FurnitureSpec] = []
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
			_walk(e, sp, side, table, grid, rng, out)
	return out


## Eine Gehwegseite ablaufen.
static func _walk(
	e: StreetGraph.Edge,
	sp: StreetSpans.Span,
	side: float,
	table: Dictionary,
	grid: Dictionary,
	rng: RandomNumberGenerator,
	out: Array[StreetFurniturePlanner.FurnitureSpec]
) -> void:
	var lateral := side * (StreetGraph.road_half(e.cls) + StreetRules.CURB_WIDTH + CURB_OFFSET)
	var lift := StreetMesher.Y_OFFSET + StreetMesher.SIDEWALK_LIFT
	var s := sp.s0 + END_CLEAR + rng.randf() * StreetFurniturePlanner.PROP_STEP * 0.5
	while s < sp.s1 - END_CLEAR:
		var prop := _pick(table, rng)
		var f: Array = StreetSpans.frame_at(e, s, lateral)
		var p: Vector3 = f[0]
		if prop != "" and not _blocked(grid, p):
			var spec := StreetFurniturePlanner.FurnitureSpec.new()
			var variants := StreetFurniturePlanner.SIGN_VARIANTS
			spec.prop = (
				variants[rng.randi_range(0, variants.size() - 1)] if prop == "schild" else prop
			)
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
