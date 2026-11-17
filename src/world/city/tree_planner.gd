class_name TreePlanner
extends RefCounted
## Verteilt GLB-Bäume in der Stadt – rein, testbar (A2.2).
##
## Strassenbäume stehen an den Gehweg-Kanten der Innenstadt, Parkbäume
## (linde/ahorn/platane/kirsche/ginkgo) in den Park-Fächern, neonbaum selten
## im Kern, fichte/kiefer/birke in den Land-Fächern am Rand. Mindestabstand
## je zwei Bäume: 1.5 × max(krone_radius_m). Deterministisch über [rng].


## Ein Baum: Art, Fußpunkt und Drehung (für Wind-Phasenversatz).
class Spec:
	extends RefCounted
	## GLB-Art, z. B. "linde".
	var species: String = ""
	## Fußpunkt, y = Bordsteinhöhe bzw. 0.
	var position: Vector3 = Vector3.ZERO
	## Zufällige Drehung um Y.
	var yaw: float = 0.0


## Schrittweite der Straßenbäume entlang der Gehweg-Kanten.
const STREET_STEP: float = 18.0
## Raster-Schrittweite der Parkbäume je Fach.
const PARK_STEP: float = 16.0
## Raster-Schrittweite der Randbäume (fichte/kiefer/birke, nur Sichtstufe Nah).
const EDGE_STEP: float = 12.0
## Mindestabstand zu Laternen.
const LAMP_CLEARANCE: float = 3.0
## Umkreis um Überwege ohne Bäume.
const CROSSWALK_CLEARANCE: float = 1.0
## Faktor auf den Kronenradius für den Mindestabstand je zwei Bäume.
const CROWN_FACTOR: float = 1.5
## Abstand der Baum-Fußpunkte vom Fachrand (nicht auf die Straße).
const CELL_MARGIN: float = 2.0
## Abstand des Straßenbaums vom Bordstein.
const CURB_OFFSET: float = 0.8
## Halbe Werte für Mitten.
const HALF: float = 0.5
## Arten je Zone.
const PARK_SPECIES: PackedStringArray = ["linde", "ahorn", "platane", "kirsche", "ginkgo"]
const EDGE_SPECIES: PackedStringArray = ["fichte", "kiefer", "birke"]
const STREET_SPECIES: String = "strassenbaum"
const NEON_SPECIES: String = "neonbaum"
## Chance eines neonbaums statt eines Straßenbaums im Kern.
const NEON_CHANCE: float = 0.06


## Verteilt alle Bäume und liefert die Baupläne.
static func plan(
	network: RoadNetwork, graph: SidewalkGraph, lamps: Array[Vector3], rng: RandomNumberGenerator
) -> Array[Spec]:
	var specs: Array[Spec] = []
	_walk_streets(network, graph, lamps, rng, specs)
	_fill_cells(network, rng, specs)
	return specs


## Straßenbäume entlang der Gehweg-Kanten (ohne Überweg-Kanten) im Kern.
static func _walk_streets(
	network: RoadNetwork,
	graph: SidewalkGraph,
	lamps: Array[Vector3],
	rng: RandomNumberGenerator,
	specs: Array[Spec]
) -> void:
	var offset: float = network.config.sidewalk_width * HALF - CURB_OFFSET
	for a: int in graph.nodes.size():
		for b: int in graph.neighbors[a]:
			if b <= a or graph.crossing_between(a, b) >= 0:
				continue
			var pa: Vector2 = graph.nodes[a]
			var pb: Vector2 = graph.nodes[b]
			var dir: Vector2 = (pb - pa).normalized()
			var perp := _toward_road(network, (pa + pb) * HALF, dir)
			var length: float = pa.distance_to(pb)
			var t: float = STREET_STEP * HALF + rng.randf() * STREET_STEP * HALF
			while t < length - STREET_STEP * HALF:
				var p: Vector2 = pa + dir * t + perp * offset
				var zone_ok: bool = _zone(network, p) == ZoneMap.Zone.DOWNTOWN
				var species: String = NEON_SPECIES if rng.randf() < NEON_CHANCE else STREET_SPECIES
				if zone_ok and _clear(network, p, lamps, specs, TreeAssets.krone_radius(species)):
					specs.append(_spec(species, p, network.config.curb_height, rng))
				t += STREET_STEP


## Park- und Randbäume auf dem Fach-Raster der Zonenkarte.
static func _fill_cells(
	network: RoadNetwork, rng: RandomNumberGenerator, specs: Array[Spec]
) -> void:
	var zones: ZoneMap = network.zones
	if zones == null:
		return
	for col: int in zones.columns:
		for row: int in zones.rows:
			var zone: int = zones.zone_at_cell(col, row)
			var step: float = PARK_STEP
			var pick: PackedStringArray = PARK_SPECIES
			if zone == ZoneMap.Zone.RURAL:
				step = EDGE_STEP
				pick = EDGE_SPECIES
			elif zone != ZoneMap.Zone.PARK:
				continue
			_fill_cell(network, zones, col, row, step, pick, rng, specs)


## Ein Fach auf dem Raster mit Jitter füllen (Park- oder Landbäume).
static func _fill_cell(
	network: RoadNetwork,
	zones: ZoneMap,
	col: int,
	row: int,
	step: float,
	pick: PackedStringArray,
	rng: RandomNumberGenerator,
	specs: Array[Spec]
) -> void:
	var rect := (
		Rect2(
			Vector2(zones.bounds_x[col], zones.bounds_z[row]),
			Vector2(
				zones.bounds_x[col + 1] - zones.bounds_x[col],
				zones.bounds_z[row + 1] - zones.bounds_z[row]
			)
		)
		. grow(-CELL_MARGIN)
	)
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var x: float = rect.position.x + rng.randf() * step * HALF
	while x < rect.end.x:
		var z: float = rect.position.y + rng.randf() * step * HALF
		while z < rect.end.y:
			var p := Vector2(x, z)
			var species: String = pick[rng.randi_range(0, pick.size() - 1)]
			if _clear(network, p, [], specs, TreeAssets.krone_radius(species)):
				specs.append(_spec(species, p, 0.0, rng))
			z += step
		x += step


## Ein Bauplan für eine Art an [p] mit zufälliger Drehung.
static func _spec(species: String, p: Vector2, y: float, rng: RandomNumberGenerator) -> Spec:
	var spec := Spec.new()
	spec.species = species
	spec.position = Vector3(p.x, y, p.y)
	spec.yaw = rng.randf() * TAU
	return spec


## Senkrechte auf die Kante, die zur nächsten Straßenmittellinie zeigt.
static func _toward_road(network: RoadNetwork, mid: Vector2, dir: Vector2) -> Vector2:
	if absf(dir.x) > HALF:
		var best := 0.0
		var best_d := INF
		for z: float in network.road_lines_z:
			if absf(mid.y - z) < best_d:
				best_d = absf(mid.y - z)
				best = signf(z - mid.y)
		return Vector2(0.0, best if best != 0.0 else 1.0)
	var best_x := 0.0
	var best_dx := INF
	for x: float in network.road_lines_x:
		if absf(mid.x - x) < best_dx:
			best_dx = absf(mid.x - x)
			best_x = signf(x - mid.x)
	return Vector2(best_x if best_x != 0.0 else 1.0, 0.0)


## Zone am Punkt; ohne Zonenkarte überall Kern.
static func _zone(network: RoadNetwork, p: Vector2) -> int:
	if network.zones == null:
		return ZoneMap.Zone.DOWNTOWN
	return network.zones.zone_at(p)


## Darf an [p] ein Baum mit Kronenradius [new_radius] stehen? Nicht auf
## Fahrbahn/Überweg/Laterne und mit Mindestabstand 1.5 × max(Kronenradien).
static func _clear(
	network: RoadNetwork, p: Vector2, lamps: Array[Vector3], specs: Array[Spec], new_radius: float
) -> bool:
	var hw: float = network.config.road_half_width
	for line: float in network.road_lines_x:
		if absf(p.x - line) <= hw:
			return false
	for line: float in network.road_lines_z:
		if absf(p.y - line) <= hw:
			return false
	for cw: Rect2 in network.crosswalks:
		if cw.grow(CROSSWALK_CLEARANCE).has_point(p):
			return false
	for lamp: Vector3 in lamps:
		if Vector2(lamp.x, lamp.z).distance_squared_to(p) < LAMP_CLEARANCE * LAMP_CLEARANCE:
			return false
	for s: Spec in specs:
		var need: float = CROWN_FACTOR * maxf(TreeAssets.krone_radius(s.species), new_radius)
		if Vector2(s.position.x, s.position.z).distance_squared_to(p) < need * need:
			return false
	return true
