class_name PlantPlanner
extends RefCounted
## Verteilt Hecken, Rasen, Grasbüschel, Beete und Büsche in Parks und
## Vorgärten – rein, testbar (A2.3).
##
## Heckenmodule (2 m, offen je `anschluss`) liegen lückenlos auf dem 2-m-
## Raster: Ring um jeden Park, Frontlinie vor jedem Vorort-Fach. Rasenplatten
## kacheln die Parkfläche, Grasbüschel stehen bis 30 m (Sichtstufe Nah),
## Beete und Büsche in Parks und Vorgärten. Deterministisch über [rng].


## Ein Pflanzteil: GLB-Name, Fußpunkt, Drehung und Skalierung.
class Spec:
	extends RefCounted
	## GLB-Name, z. B. "hecke_gerade".
	var prop: String = ""
	## Fußpunkt, y = 0.
	var position: Vector3 = Vector3.ZERO
	## Drehung um Y.
	var yaw: float = 0.0
	## Skalierung in der XZ-Ebene (Rasenplatten 2×, sonst 1).
	var scale: float = 1.0


## Hecke innen am Parkrand.
const HEDGE_INSET: float = 0.5
## Ecke der Hecke belegt je Seite 2 m.
const CORNER_LEN: float = 2.0
## Raster der Grasbüschel und Chance je Punkt.
const TUFT_STEP: float = 1.6
const TUFT_CHANCE: float = 0.5
## Raster der Büsche und Chance je Punkt.
const BUSH_STEP: float = 3.0
const BUSH_CHANCE: float = 0.4
## Beet-Reihen innen im Park.
const BED_INSET: float = 3.0
## Vorgarten-Hecke innen am Fachrand.
const FRONT_INSET: float = 1.2
## Randversatz der Front-Hecke an den Fachkanten.
const FRONT_MARGIN: float = 1.0
## Rasenplatten innen am Heckenring, im 2-m-Raster (A2.4: 1-m-Raster der
## ~9k-Dreiecke-Platten wäre zu teuer, Boden-Mesh skaliert 2×).
const LAWN_INSET: float = 1.2
const LAWN_STEP: float = 2.0
## Halbe Werte für Mitten.
const HALF: float = 0.5
## Modulänge der Hecke aus den extras.
const MODULE: float = 2.0

## Typpakete.
const TUFTS: PackedStringArray = [
	"grasbuechel_kurz",
	"grasbuechel_lang",
	"grasbuechel_wild",
	"grasbuechel_neon",
	"ziergras",
	"klee"
]
const LAWNS: PackedStringArray = ["rasen_platte"]
const BUSHES: PackedStringArray = [
	"kugelbusch",
	"buchs_kugel",
	"buchs_kegel",
	"hortensie",
	"rhododendron",
	"flieder",
	"farn",
	"leuchtbusch"
]
const BEDS: PackedStringArray = ["beet_lang", "beet_neon", "beet_rund"]


## Verteilt alle Pflanzen und liefert die Baupläne.
static func plan(network: RoadNetwork, rng: RandomNumberGenerator) -> Array[Spec]:
	var specs: Array[Spec] = []
	var zones: ZoneMap = network.zones
	if zones == null:
		return specs
	for col: int in zones.columns:
		for row: int in zones.rows:
			var zone: int = zones.zone_at_cell(col, row)
			if zone != ZoneMap.Zone.PARK and zone != ZoneMap.Zone.SUBURB:
				continue
			var slab := _slab_rect(network, zones, col, row)
			if zone == ZoneMap.Zone.PARK:
				_park_cell(network, slab, rng, specs)
			else:
				_front_garden(slab, rng, specs)
	return specs


## Park-Fach: Heckenring am Grundstücksrand, Rasen, Büschel, Beete, Büsche.
static func _park_cell(
	network: RoadNetwork, slab: Rect2, rng: RandomNumberGenerator, specs: Array[Spec]
) -> void:
	var lot: Rect2 = slab.grow(-network.config.sidewalk_width)
	_hedge_ring(lot.grow(HEDGE_INSET), specs)
	_lawn_tiles(lot.grow(-LAWN_INSET), rng, specs)
	_scatter(lot.grow(-LAWN_INSET), TUFT_STEP, TUFT_CHANCE, TUFTS, rng, specs)
	_bed_rows(lot.grow(-BED_INSET), rng, specs)
	_scatter(lot.grow(-BED_INSET), BUSH_STEP, BUSH_CHANCE, BUSHES, rng, specs)


## Vorgarten am Westrand des Fachs: Hecken-Front mit Endmodulen, Beet, Busch.
static func _front_garden(slab: Rect2, rng: RandomNumberGenerator, specs: Array[Spec]) -> void:
	var x: float = slab.position.x + FRONT_INSET
	var z0: float = slab.position.y + FRONT_MARGIN
	var z1: float = slab.end.y - FRONT_MARGIN
	_hedge_run(Vector2(x, z0), Vector2(0.0, 1.0), z1 - z0, specs)
	var mid := Vector2(x + 1.0, (z0 + z1) * HALF)
	specs.append(_spec(BEDS[rng.randi_range(0, BEDS.size() - 1)], mid, rng.randf() * TAU))
	specs.append(
		_spec(
			BUSHES[rng.randi_range(0, BUSHES.size() - 1)],
			mid + Vector2(1.5, 0.0),
			rng.randf() * TAU
		)
	)


## Geschlossener Heckenring um [rect]: Ecken + gerade Module je Seite.
static func _hedge_ring(rect: Rect2, specs: Array[Spec]) -> void:
	var x0: float = rect.position.x
	var z0: float = rect.position.y
	var x1: float = rect.end.x
	var z1: float = rect.end.y
	# Ecken: yaw so, dass x+ und Blender-y+ (= Godot -z) zu den Seiten zeigen.
	specs.append(_spec("hecke_ecke", Vector2(x0, z0), -PI * HALF))
	specs.append(_spec("hecke_ecke", Vector2(x1, z0), PI))
	specs.append(_spec("hecke_ecke", Vector2(x1, z1), PI * HALF))
	specs.append(_spec("hecke_ecke", Vector2(x0, z1), 0.0))
	_run_along(Vector2(x0, z0), Vector2(1.0, 0.0), x1 - x0 - 2.0 * CORNER_LEN, 0.0, specs)
	_run_along(Vector2(x1, z0), Vector2(0.0, 1.0), z1 - z0 - 2.0 * CORNER_LEN, PI * HALF, specs)
	_run_along(Vector2(x1, z1), Vector2(-1.0, 0.0), x1 - x0 - 2.0 * CORNER_LEN, PI, specs)
	_run_along(Vector2(x0, z1), Vector2(0.0, -1.0), z1 - z0 - 2.0 * CORNER_LEN, -PI * HALF, specs)


## Offene Heckenlinie von [start] in Richtung [dir] über [length]: Enden mit
## hecke_ende, dazwischen gerade Module auf dem 2-m-Raster (Lücke mittig).
static func _hedge_run(start: Vector2, dir: Vector2, length: float, specs: Array[Spec]) -> void:
	if length < MODULE:
		return
	var n: int = int(floorf((length - MODULE) / MODULE))
	var first: float = (length - float(n + 1) * MODULE) * HALF + MODULE * HALF
	specs.append(_spec("hecke_ende", start + dir * first, _yaw_for(dir, true)))
	for i: int in n:
		specs.append(
			_spec("hecke_gerade", start + dir * (first + MODULE * (i + 1)), _yaw_for(dir, false))
		)
	specs.append(_spec("hecke_ende", start + dir * (length - first), _yaw_for(dir, false)))


## Gerade Module ohne Enden von [start] in Richtung [dir] (Ringseiten).
static func _run_along(
	start: Vector2, dir: Vector2, length: float, yaw: float, specs: Array[Spec]
) -> void:
	var n: int = int(floorf(length / MODULE))
	if n <= 0:
		return
	var first: float = (length - float(n) * MODULE) * HALF + MODULE * HALF
	for i: int in n:
		specs.append(_spec("hecke_gerade", start + dir * (first + MODULE * i), yaw))


## Rasenplatten kacheln [rect] im 2-m-Raster (skaliert 2×, A2.4-Perf).
static func _lawn_tiles(rect: Rect2, rng: RandomNumberGenerator, specs: Array[Spec]) -> void:
	var x: float = rect.position.x
	while x < rect.end.x:
		var z: float = rect.position.y
		while z < rect.end.y:
			var spec := _spec(
				LAWNS[rng.randi_range(0, LAWNS.size() - 1)],
				Vector2(x + LAWN_STEP * HALF, z + LAWN_STEP * HALF),
				0.0
			)
			spec.scale = LAWN_STEP
			specs.append(spec)
			z += LAWN_STEP
		x += LAWN_STEP


## Beet-Reihe entlang der langen Seiten von [rect].
static func _bed_rows(rect: Rect2, rng: RandomNumberGenerator, specs: Array[Spec]) -> void:
	var y0: float = rect.position.y + MODULE * HALF
	var y1: float = rect.end.y - MODULE * HALF
	var x: float = rect.position.x + MODULE * HALF
	while x < rect.end.x - MODULE * HALF:
		specs.append(_spec(BEDS[rng.randi_range(0, 1)], Vector2(x, y0), 0.0))
		specs.append(_spec(BEDS[rng.randi_range(0, 1)], Vector2(x, y1), PI))
		x += MODULE


## Zufällige Punkte auf einem Raster in [rect]: Büschel oder Büsche.
static func _scatter(
	rect: Rect2,
	step: float,
	chance: float,
	pick: PackedStringArray,
	rng: RandomNumberGenerator,
	specs: Array[Spec]
) -> void:
	var x: float = rect.position.x + rng.randf() * step * HALF
	while x < rect.end.x:
		var z: float = rect.position.y + rng.randf() * step * HALF
		while z < rect.end.y:
			if rng.randf() < chance:
				specs.append(
					_spec(
						pick[rng.randi_range(0, pick.size() - 1)], Vector2(x, z), rng.randf() * TAU
					)
				)
			z += step
		x += step


## Ein Bauplan für [prop] an [p] mit Drehung [yaw].
static func _spec(prop: String, p: Vector2, yaw: float) -> Spec:
	var spec := Spec.new()
	spec.prop = prop
	spec.position = Vector3(p.x, 0.0, p.y)
	spec.yaw = yaw
	return spec


## Drehung, damit die Hecke in Richtung [dir] läuft; [flip] dreht das Ende.
static func _yaw_for(dir: Vector2, flip: bool) -> float:
	var yaw: float = 0.0
	if absf(dir.x) > HALF:
		yaw = 0.0 if dir.x > 0.0 else PI
	elif dir.y < 0.0:
		yaw = -PI * HALF
	else:
		yaw = PI * HALF
	return yaw + (PI if flip else 0.0)


## Fach-Rechteck der Zonenkarte (Straßenmittellinie bis Mittellinie).
static func _cell_rect(zones: ZoneMap, col: int, row: int) -> Rect2:
	return Rect2(
		Vector2(zones.bounds_x[col], zones.bounds_z[row]),
		Vector2(
			zones.bounds_x[col + 1] - zones.bounds_x[col],
			zones.bounds_z[row + 1] - zones.bounds_z[row]
		)
	)


## Bauplattform des Fachs: zwischen den Fahrbahnrändern (wie road_network).
static func _slab_rect(network: RoadNetwork, zones: ZoneMap, col: int, row: int) -> Rect2:
	var r: float = network.config.road_half_width
	var x0: float = zones.bounds_x[col] + (r if col > 0 else 0.0)
	var x1: float = zones.bounds_x[col + 1] - (r if col + 1 < zones.columns else 0.0)
	var z0: float = zones.bounds_z[row] + (r if row > 0 else 0.0)
	var z1: float = zones.bounds_z[row + 1] - (r if row + 1 < zones.rows else 0.0)
	return Rect2(Vector2(x0, z0), Vector2(x1 - x0, z1 - z0))
