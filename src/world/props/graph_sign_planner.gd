class_name GraphSignPlanner
extends RefCounted
## Neonschilder für die GLB-Gebäude der neuen Stadt (E4 S3.2): je Gebäude die
## Grundrisskante, die einer Straße am nächsten liegt, bekommt mit
## [constant SHOP_CHANCE] ein Ladenschild; hohe Gruppen dazu mit
## [constant VERTICAL_CHANCE] eine hochgestellte Schrift. Maße, Texte und
## Farben wie im [SignPlanner]. Deterministisch über [rng].

## Gruppen ohne Schilder (eigene Bildschirme bzw. eingezäunt).
const SKIP: Array[String] = ["broadway", "industrie", "werkviertel"]
## Gruppen mit hohen Fassaden (hochgestellte Schrift möglich).
const TALL: Array[String] = ["hochhaeuser", "wolkenkratzer", "stadtbauten", "bahnhofsviertel"]
const SHOP_CHANCE := 0.45
const VERTICAL_CHANCE := 0.4
## Fassaden weiter als das von einer Straßenmitte bekommen kein Schild (m).
const MAX_STREET_DIST := 22.0
## Rasterweite der Straßenstützpunkte (m).
const CELL := 8.0
## Höhenband der Unterkante hochgestellter Schrift.
const VERTICAL_BASE := Vector2(5.0, 9.0)


## Alle Schilder für [buildings].
static func plan(
	graph: StreetGraph, buildings: Array[GlbPlacement], rng: RandomNumberGenerator
) -> Array[SignSpec]:
	var grid := _street_grid(graph)
	var out: Array[SignSpec] = []
	for b: GlbPlacement in buildings:
		if SKIP.has(b.group) or b.footprint.size() < 3:
			continue
		var face := _street_face(b.footprint, grid)
		if face.is_empty():
			continue
		var y := b.transform.origin.y
		if rng.randf() < SHOP_CHANCE:
			out.append(_shop(face, y, rng))
		if TALL.has(b.group) and rng.randf() < VERTICAL_CHANCE:
			out.append(_vertical(face, y, rng))
	return out


## Stützpunkte aller Kanten alle [constant CELL] m in Rasterzellen.
static func _street_grid(graph: StreetGraph) -> Dictionary:
	var grid := {}
	for e: StreetGraph.Edge in graph.edges:
		var len := StreetMesher.path_length(e.points)
		var s := 0.0
		while s <= len:
			var p: Vector3 = StreetMesher.point_at(e.points, s)[0]
			var c := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
			if not grid.has(c):
				grid[c] = PackedVector2Array()
			var arr: PackedVector2Array = grid[c]
			arr.append(Vector2(p.x, p.z))
			grid[c] = arr
			s += CELL * 0.5
	return grid


## Straßennächste Kante: {mid, normal (Vector3, nach außen), length}; leer = keine.
static func _street_face(fp: PackedVector2Array, grid: Dictionary) -> Dictionary:
	var centroid := Vector2.ZERO
	for q: Vector2 in fp:
		centroid += q
	centroid /= float(fp.size())
	var best := {}
	var best_d := MAX_STREET_DIST
	for k: int in fp.size():
		var a := fp[k]
		var b := fp[(k + 1) % fp.size()]
		var mid := (a + b) * 0.5
		var n := Vector2(-(b - a).y, (b - a).x).normalized()
		if n.dot(mid - centroid) < 0.0:
			n = -n
		var d := _nearest(grid, mid)
		if d < best_d and a.distance_to(b) > 3.0:
			best_d = d
			best = {"mid": mid, "normal": Vector3(n.x, 0.0, n.y), "length": a.distance_to(b)}
	return best


static func _nearest(grid: Dictionary, p: Vector2) -> float:
	var c := Vector2i(floori(p.x / CELL), floori(p.y / CELL))
	var best := INF
	for dx: int in range(-3, 4):
		for dz: int in range(-3, 4):
			for q: Vector2 in grid.get(c + Vector2i(dx, dz), PackedVector2Array()):
				best = minf(best, p.distance_to(q))
	return best


static func _shop(face: Dictionary, y: float, rng: RandomNumberGenerator) -> SignSpec:
	var texts := SignPlanner.SHOP_TEXTS
	var text: String = texts[rng.randi_range(0, texts.size() - 1)]
	var length: float = face["length"]
	var w := minf(
		length * SignPlanner.SHOP_WIDTH_FACTOR,
		float(text.length()) * SignPlanner.LETTER_WIDTH + SignPlanner.SHOP_PAD
	)
	var mid: Vector2 = face["mid"]
	var n: Vector3 = face["normal"]
	var spec := SignSpec.new()
	spec.kind = SignSpec.Kind.SHOP
	spec.text = text
	spec.center = (
		Vector3(mid.x, y + SignPlanner.SHOP_Y, mid.y) + n * (SignPlanner.SHOP_DEPTH * 0.5)
	)
	spec.normal = n
	spec.size = Vector3(w, SignPlanner.SHOP_HEIGHT, SignPlanner.SHOP_DEPTH)
	spec.facade_width = length
	_finish(spec, rng)
	return spec


static func _vertical(face: Dictionary, y: float, rng: RandomNumberGenerator) -> SignSpec:
	var texts := SignPlanner.VERTICAL_TEXTS
	var text: String = texts[rng.randi_range(0, texts.size() - 1)]
	var h := float(text.length()) * SignPlanner.LETTER_HEIGHT + SignPlanner.VERTICAL_PAD
	var base := rng.randf_range(VERTICAL_BASE.x, VERTICAL_BASE.y)
	var mid: Vector2 = face["mid"]
	var n: Vector3 = face["normal"]
	var along := Vector3(-n.z, 0.0, n.x)
	var shift := (rng.randf() - 0.5) * 0.6 * float(face["length"])
	var spec := SignSpec.new()
	spec.kind = SignSpec.Kind.VERTICAL
	spec.text = text
	spec.center = (
		Vector3(mid.x, y + base + h * 0.5, mid.y) + n * SignPlanner.VERTICAL_OUT + along * shift
	)
	spec.normal = along
	spec.size = Vector3(SignPlanner.VERTICAL_DEPTH, h, SignPlanner.VERTICAL_THICK)
	spec.facade_width = face["length"]
	_finish(spec, rng)
	return spec


static func _finish(spec: SignSpec, rng: RandomNumberGenerator) -> void:
	var index: int = rng.randi_range(0, NeonPalette.NEON_COLORS.size() - 1)
	spec.color = NeonPalette.NEON_COLORS[index]
	spec.flicker = rng.randf() < SignPlanner.FLICKER_CHANCE
	spec.flicker_phase = rng.randf() * SignPlanner.FLICKER_CYCLE
