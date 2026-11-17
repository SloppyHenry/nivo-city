class_name PlantPlanner
extends RefCounted
## Verteilt Hecken, Beete und Büsche in den Vorgärten der Vorstadt – rein,
## testbar (A2.3).
##
## Heckenmodule (2 m, offen je `anschluss`) liegen lückenlos auf dem 2-m-
## Raster als Frontlinie vor jedem Vorort-Fach. Deterministisch über [rng].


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


## Vorgarten-Hecke innen am Fachrand.
const FRONT_INSET: float = 1.2
## Randversatz der Front-Hecke an den Fachkanten.
const FRONT_MARGIN: float = 1.0
## Halbe Werte für Mitten.
const HALF: float = 0.5
## Modulänge der Hecke aus den extras.
const MODULE: float = 2.0

## Typpakete.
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
			if zones.zone_at_cell(col, row) != ZoneMap.Zone.SUBURB:
				continue
			_front_garden(_slab_rect(network, zones, col, row), rng, specs)
	return specs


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
