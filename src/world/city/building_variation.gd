class_name BuildingVariation
extends RefCounted
## Variation der Baupltze: Brachflche, Kran-Baustelle, Tankstelle,
## L-fluegel, Turmspitze und Dachform. Der [BuildingPlanner] ruft diese
## Helfer; alle Entscheidungen laufen deterministisch ber den rng.

## Anteil leer bleibender Grundstcke (Brachflchen).
const VACANT_CHANCE: float = 0.12
## Anteil der Grundstcke als Kran-Baustelle.
const CRANE_CHANCE: float = 0.08
## Anteil der Grundstcke als Tankstelle.
const GAS_CHANCE: float = 0.06
## Wahrscheinlichkeit fr ein L-frmiges Gebude.
const L_CHANCE: float = 0.2
## Anteil der Umland-Huser mit Schrdach.
const GAMBREL_CHANCE: float = 0.35
## Anteil der Umland-Huser mit Sattdach.
const GABLE_CHANCE: float = 0.2
## Hhenband der Dachfirste.
const ROOF_DEPTH := Vector2(1.2, 2.4)
## Ab dieser Hhe darf eine Turmspitze stehen.
const SPIRE_MIN_HEIGHT: float = 26.0
## Wahrscheinlichkeit fr eine Turmspitze im Kern.
const SPIRE_CHANCE: float = 0.3
## Hhenband der Turmspitzen.
const SPIRE_HEIGHT := Vector2(4.0, 8.0)
## Hhenband der Kran-Masten.
const CRANE_HEIGHT := Vector2(12.0, 18.0)
## Randabstand der Kran-Bauflche vom Grundstck.
const PAD_INSET := 0.6
## Hhe der Kran-Bauflche.
const PAD_HEIGHT := 0.25
## Breite von Mast, Ausarm und Sttzen.
const MAST_WIDTH: float = 0.3
## Anteil der Mastbreite (Halbierung).
const HALF_WIDTH := 0.15
## Dicke des Ausarms und seine Tiefe ber dem Mastende.
const JIB_THICK := 0.3
## Kanten des Gegengewichts (x-Breite und Tiefe ber dem Ausarm).
const COUNTER := Vector2(1.4, 0.6)
## Randabstand des Tankstellendachs vom Grundstck.
const CANOPY_MARGIN := 0.8
## Hhe des Tankstellendachs.
const CANOPY_HEIGHT := 3.2
## Randabstand der Sttzen unter dem Dach.
const PILLAR_MARGIN := 0.6
## Grundma der Tankinseln in x und z.
const ISLAND_SIZE := Vector2(2.4, 0.7)
## Hhenband der Tankinseln.
const ISLAND_HEIGHT := Vector2(0.8, 1.2)
## Anteil der Flügeltiefe an der Gebäudetreite.
const WING_DEPTH := 0.45
## Dauer eines Blinkzyklus' (fhrt den Phasenversatz des Kranes).
const PHASE_CYCLE := 1.6
## Halbierung einer Kantenlange.
const HALF := 0.5


## Kran-Baustelle: Bauflche, Mast, Ausarm und Gegengewicht als Dachbauteile.
static func crane_site(rect: Rect2, rng: RandomNumberGenerator) -> BuildingSpec:
	var spec := BuildingSpec.new()
	spec.crane = true
	var pad := rect.grow(-PAD_INSET)
	spec.footprint = pad
	spec.height = rng.randf_range(CRANE_HEIGHT.x, CRANE_HEIGHT.y)
	spec.base_color = NeonPalette.METAL_DARK
	spec.window_density = 0.0
	spec.antenna_phase = rng.randf() * PHASE_CYCLE
	spec.roof_units.append(
		AABB(
			Vector3(pad.position.x, 0.0, pad.position.y),
			Vector3(pad.size.x, PAD_HEIGHT, pad.size.y)
		)
	)
	var center := pad.get_center()
	var mast_z := center.y - HALF_WIDTH
	spec.roof_units.append(
		AABB(
			Vector3(center.x - HALF_WIDTH, 0.0, mast_z),
			Vector3(MAST_WIDTH, spec.height, MAST_WIDTH)
		)
	)
	spec.roof_units.append(
		AABB(
			Vector3(pad.position.x, spec.height - JIB_THICK, mast_z),
			Vector3(pad.size.x, JIB_THICK, MAST_WIDTH)
		)
	)
	spec.roof_units.append(
		AABB(
			Vector3(pad.position.x, spec.height - JIB_THICK - COUNTER.y, mast_z),
			Vector3(COUNTER.x, COUNTER.y, MAST_WIDTH)
		)
	)
	return spec


## Tankstelle: Dach mit Neonrand, Sttzen an den Ecken und zwei Tankinseln.
static func gas_station(rect: Rect2, rng: RandomNumberGenerator) -> BuildingSpec:
	var spec := BuildingSpec.new()
	spec.gas = true
	spec.footprint = rect.grow(-CANOPY_MARGIN)
	spec.height = CANOPY_HEIGHT
	spec.base_color = NeonPalette.METAL_DARK
	spec.window_density = 0.0
	spec.neon_edge = true
	spec.neon_color = _neon_color(rng)
	for corner: Vector2 in _corners(spec.footprint.grow(-PILLAR_MARGIN)):
		var base := Vector3(corner.x - HALF_WIDTH, 0.0, corner.y - HALF_WIDTH)
		spec.roof_units.append(AABB(base, Vector3(MAST_WIDTH, CANOPY_HEIGHT, MAST_WIDTH)))
	var center := spec.footprint.get_center()
	var offset := minf(2.2, spec.footprint.size.x * HALF)
	for side: float in [1.0, -1.0]:
		var h := rng.randf_range(ISLAND_HEIGHT.x, ISLAND_HEIGHT.y)
		var x := center.x + side * offset - ISLAND_SIZE.x * HALF
		spec.roof_units.append(
			AABB(Vector3(x, 0.0, center.y - HALF_WIDTH), Vector3(ISLAND_SIZE.x, h, ISLAND_SIZE.y))
		)
	return spec


## Die vier Ecken eines Rechtecks der xz-Ebene.
static func _corners(rect: Rect2) -> Array[Vector2]:
	return [
		rect.position,
		Vector2(rect.end.x, rect.position.y),
		Vector2(rect.position.x, rect.end.y),
		rect.end
	]


## Zufallsfarbe aus der Neonliste der Palette.
static func _neon_color(rng: RandomNumberGenerator) -> Color:
	var index := rng.randi_range(0, NeonPalette.NEON_COLORS.size() - 1)
	return NeonPalette.NEON_COLORS[index]


## Schrdach oder Sattdach auf flchen Umland-Husern; der Kern bleibt flch.
static func pick_roof_form(spec: BuildingSpec, rng: RandomNumberGenerator) -> void:
	if spec.near or spec.has_setback:
		return
	var roll := rng.randf()
	if roll >= GAMBREL_CHANCE + GABLE_CHANCE:
		return
	spec.roof_depth = rng.randf_range(ROOF_DEPTH.x, ROOF_DEPTH.y)
	if roll < GAMBREL_CHANCE:
		spec.roof_form = int(BuildingSpec.Roof.GAMBREL)
		return
	spec.roof_form = int(BuildingSpec.Roof.GABLE)
	spec.roof_ridge_x = rng.randf() < 0.5


## L-frmiger Fluegel am Rand der Grundflche (flcher Krer spter).
static func maybe_wing(spec: BuildingSpec, rng: RandomNumberGenerator) -> void:
	if spec.near or rng.randf() >= L_CHANCE:
		return
	var foot := spec.footprint
	var depth := foot.size.y * WING_DEPTH
	var z := foot.end.y - depth if rng.randf() < 0.5 else foot.position.y
	spec.wing = Rect2(Vector2(foot.position.x, z), Vector2(foot.size.x * 0.6, depth))


## Turmspitze auf hohen Kern-Twrmen; sie ersetzt die Antenne.
static func maybe_spire(spec: BuildingSpec, rng: RandomNumberGenerator) -> void:
	if not spec.near or spec.top_height() < SPIRE_MIN_HEIGHT:
		return
	if rng.randf() >= SPIRE_CHANCE:
		return
	spec.has_spire = true
	spec.has_antenna = false
	spec.spire_height = rng.randf_range(SPIRE_HEIGHT.x, SPIRE_HEIGHT.y)
