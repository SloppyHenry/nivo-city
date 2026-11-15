class_name ZonePlanner
extends RefCounted
## Legt die Zonen der Region fest: Kern, Vorstadtring, dann Cluster am Rand.
##
## Rein und deterministisch: gleicher Seed ergibt dieselbe Karte.
## Rueckgabe als [ZoneMap] ueber alle Blockfacher.
##
## Der Kern ist das ursprungliche Türmfeld der alten Karte (Radius 236 m);
## die Stadtteile bekommen den zusaetzlichen Ring zwischen Kern und Rand.

const DOWNTOWN_RADIUS := 236.0
const SUBURB_RADIUS := 380.0
const INDUSTRY_RADIUS := 90.0
const WATER_RADIUS := 110.0
const PARK_CHANCE := 0.10
## Wellen am Vorstadtrand: die Grenze zwischen Stadt und Land laelt nicht
## kreisrund, sondern atmet. Der Kern bleibt das Raster, nur der Rand wird natur.
const SUBURB_WAVE := 46.0
## Eckbereich des Kerns: die alten Straassenblocks bleiben Vorstadt.
const SUBURB_FLOOR := 300.0
## eigener Seed-Versatz der Wellen, damit die Cluster-Zuege unverändert bleiben
const WAVE_OFFSET := 1013
## drei Wellen: Frequenzen und Phasen
const WAVE_FREQ: Array[int] = [3, 5, 8]
const WAVE_WEIGHT: Array[float] = [0.55, 0.3, 0.18]


## Straßenmittellinien einer Achse; beide Achsen sind identisch.
static func road_lines(city: CityConfig) -> Array[float]:
	var lines: Array[float] = []
	var half := float(city.grid_count - 1) * 0.5
	for i: int in city.grid_count:
		lines.append((float(i) - half) * city.block_spacing)
	return lines


## Legt die Zone je Fach fest und liefert die fertige Karte.
static func plan(city: CityConfig, rng: RandomNumberGenerator) -> ZoneMap:
	var lines := road_lines(city)
	var bx := ZoneMap.boundaries(lines, city.half_extent)
	var bz := ZoneMap.boundaries(lines, city.half_extent)
	var columns := bx.size() - 1
	var rows := bz.size() - 1
	var zones: Array[int] = []
	var outside: Array[int] = []
	var waves := _wave_phases(rng)
	for col: int in columns:
		for row: int in rows:
			var center := _center(bx, bz, col, row)
			var zone := _base_zone(center, waves)
			zones.append(zone)
			if zone == ZoneMap.Zone.RURAL:
				outside.append(col * rows + row)
	_apply_clusters(zones, outside, bx, bz, rows, rng)
	return ZoneMap.from_config(city, zones)


## Kern bis Kernradius, Vorstadt bis zum welligen Rand, sonst Land.
## Die Eckbereiche des Kerns bleiben Vorstadt: dort steht das alte Raster.
static func _base_zone(center: Vector2, waves: Array[float]) -> int:
	var square := maxf(absf(center.x), absf(center.y))
	if square <= DOWNTOWN_RADIUS:
		return ZoneMap.Zone.DOWNTOWN
	if square <= SUBURB_FLOOR or center.length() <= _organic_radius(center, waves):
		return ZoneMap.Zone.SUBURB
	return ZoneMap.Zone.RURAL


## Wellenphasen aus einem eigenen Zufallgeber: der Seed der Karte bleibt erhalten.
static func _wave_phases(rng: RandomNumberGenerator) -> Array[float]:
	var own := RandomNumberGenerator.new()
	own.seed = rng.seed + WAVE_OFFSET
	var phases: Array[float] = []
	for f: int in WAVE_FREQ.size():
		phases.append(own.randf() * TAU)
	return phases


## Vorstadtradius in Richtung eines Punkts: der Radius atmet in drei Wellen.
static func _organic_radius(center: Vector2, waves: Array[float]) -> float:
	var angle := atan2(center.y, center.x)
	var bulge := 0.0
	for f: int in WAVE_FREQ.size():
		bulge += sin(angle * float(WAVE_FREQ[f]) + waves[f]) * WAVE_WEIGHT[f]
	return SUBURB_RADIUS + SUBURB_WAVE * bulge


## Industrie- und Wasser-Cluster um zwei Anker am Rand, Parks per Zufall.
static func _apply_clusters(
	zones: Array[int],
	outside: Array[int],
	bx: Array[float],
	bz: Array[float],
	rows: int,
	rng: RandomNumberGenerator
) -> void:
	if outside.is_empty():
		return
	var anchor_i := _anchor(outside, bx, bz, rows, rng)
	var anchor_w := _water_anchor(outside, bx, bz, rows, anchor_i, rng)
	for i: int in outside:
		var center := _center(bx, bz, i / rows, i % rows)
		if center.distance_to(anchor_i) <= INDUSTRY_RADIUS:
			zones[i] = ZoneMap.Zone.INDUSTRY
		elif center.distance_to(anchor_w) <= WATER_RADIUS:
			zones[i] = ZoneMap.Zone.WATER
		elif rng.randf() < PARK_CHANCE:
			zones[i] = ZoneMap.Zone.PARK
		else:
			zones[i] = ZoneMap.Zone.RURAL


## Mittelpunkt eines Fachs, das per Indexliste gezoen wird.
static func _anchor(
	outside: Array[int], bx: Array[float], bz: Array[float], rows: int, rng: RandomNumberGenerator
) -> Vector2:
	var pick: int = _pick(outside, rng)
	return _center(bx, bz, pick / rows, pick % rows)


## Wasser-Anker weit weg vom Industrie-Anker; sonst derselbe Punkt.
static func _water_anchor(
	outside: Array[int],
	bx: Array[float],
	bz: Array[float],
	rows: int,
	anchor_i: Vector2,
	rng: RandomNumberGenerator
) -> Vector2:
	var gap := INDUSTRY_RADIUS + WATER_RADIUS
	var far: Array[int] = []
	for i: int in outside:
		if _center(bx, bz, i / rows, i % rows).distance_to(anchor_i) > gap:
			far.append(i)
	if far.is_empty():
		return anchor_i
	var pick: int = _pick(far, rng)
	return _center(bx, bz, pick / rows, pick % rows)


## Zufallselement aus einer Indexliste.
static func _pick(list: Array[int], rng: RandomNumberGenerator) -> int:
	return list[rng.randi_range(0, list.size() - 1)]


static func _center(bx: Array[float], bz: Array[float], col: int, row: int) -> Vector2:
	return Vector2((bx[col] + bx[col + 1]) * 0.5, (bz[row] + bz[row + 1]) * 0.5)
