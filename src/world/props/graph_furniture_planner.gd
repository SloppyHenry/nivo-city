class_name GraphFurniturePlanner
extends RefCounted
## Straßenmöbel auf dem neuen [StreetGraph] (E4 S3.2): auf beiden Gehwegen jeder
## Straße mit Gehweg, 0,5 m vom Bordstein, Schauseite zur Fahrbahn. Frei bleiben
## Kreuzungsflächen samt Zebra-Zone sowie 3 m um Laternen und Ampeln. Dichte je
## Klasse: Hauptstraßen wie der alte Kern, sonst wie die alte Vorstadt.
## Deterministisch über den übergebenen Zufallsgenerator.

## Abstand zum Rand der Knotenfläche (Zebra + Haltelinie frei).
const END_CLEAR := 7.0
## Abstand des Möbels von der Bordsteinkante.
const CURB_OFFSET := 0.5
## Zellgröße des Sperrpunkt-Rasters (m).
const CELL := 4.0
## Klassen mit Kern-Dichte.
const DENSE: Array[int] = [StreetGraph.Class.MAIN, StreetGraph.Class.BOULEVARD]


## Alle Möbel; [blocked] = Laternen- und Ampelfüße.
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


## Höchstens ein Typ je Schritt (erste bestandene Chance gewinnt).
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


## Liegt [p] näher als [constant StreetFurniturePlanner.LIGHT_CLEARANCE] an einem Sperrpunkt?
static func _blocked(grid: Dictionary, p: Vector3) -> bool:
	var c := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
	var lim := StreetFurniturePlanner.LIGHT_CLEARANCE
	for dx: int in [-1, 0, 1]:
		for dz: int in [-1, 0, 1]:
			for q: Vector3 in grid.get(c + Vector2i(dx, dz), []):
				if Vector2(q.x - p.x, q.z - p.z).length_squared() < lim * lim:
					return true
	return false
