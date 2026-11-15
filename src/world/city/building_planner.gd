class_name BuildingPlanner
extends RefCounted
## Füllt Baugrundstücke mit Gebäuden nach den Regeln des Mockups.
##
## Deterministisch über den übergebenen Zufallsgenerator: gleicher Seed ergibt
## dieselbe Stadt. Es entstehen nur Baupläne ([BuildingSpec]), keine Nodes –
## dadurch ist das Ergebnis frei testbar. Alle Rechtecke liegen in der
## xz-Ebene (position = min_x/min_z, size = Breite × Tiefe).

## Abstand zum Zentrum, ab dem ein Gebäude als Kerngebiet gilt.
const NEAR_RADIUS: float = 46.0
## Größenband für Gebäude im Kern (x = Breite, y = Tiefe).
const NEAR_SIZE := Vector2(5.0, 9.0)
## Größenband für Gebäude außerhalb des Kerns.
const FAR_SIZE := Vector2(7.0, 13.0)
## Abstand zwischen zwei Gebäuden (x = schmal, y = breit).
const GAP := Vector2(0.8, 1.6)
## Kleinste Größe, die ein Gebäude haben darf.
const MIN_SIZE: float = 3.0
## Anteil der Grundstücke im Umland, die überhaupt bebaut werden.
const FAR_FILL: float = 0.75
## Höhenband für Gebäude im Kern.
const NEAR_HEIGHT := Vector2(6.0, 18.0)
## Wahrscheinlichkeit für einen Solitär im Kern.
const TALL_CHANCE: float = 0.3
## Zulage für Solitäre im Kern.
const TALL_EXTRA := Vector2(10.0, 30.0)
## Maximaler Höhenzuschlag in der Mitte des Kerns.
const CENTER_BONUS: float = 8.0
## Höhenband für Gebäude im Umland.
const FAR_HEIGHT := Vector2(10.0, 45.0)
## Ab dieser Höhe kommt ein Rücksprung infrage.
const SETBACK_MIN_HEIGHT: float = 14.0
## Wahrscheinlichkeit für ein zurückgesetztes Dachgeschoss.
const SETBACK_CHANCE: float = 0.55
## Größenband der Rücksprung-Faktoren (Grundfläche wird damit skaliert).
const SETBACK_SCALE := Vector2(0.55, 0.8)
## Mindesthöhe des Rücksprungs.
const SETBACK_HEIGHT_MIN: float = 4.0
## Anteil der Hauptkörperhöhe, der als Rücksprunghöhe dienen darf.
const SETBACK_HEIGHT_FACTOR: float = 0.6
## Größenband für die Fensterdichte.
const DENSITY := Vector2(0.18, 0.5)
## Wahrscheinlichkeit, dass alle Fenster an sind.
const FULL_LIT_CHANCE: float = 0.08
## Ab dieser Höhe darf eine Antenne aufs Dach.
const ANTENNA_MIN_HEIGHT: float = 22.0
## Wahrscheinlichkeit für eine Antenne.
const ANTENNA_CHANCE: float = 0.7
## Dauer eines Blinkzyklus' (für den Phasenversatz).
const ANTENNA_CYCLE: float = 1.6
## Wahrscheinlichkeit für eine Neonkante am Dachrand.
const NEON_EDGE_CHANCE: float = 0.4
## Anzahl möglicher Dachbauteile pro Gebäude.
const ROOF_UNIT_TRIES: int = 3
## Wahrscheinlichkeit, dass ein Dachbauteil gesetzt wird.
const ROOF_UNIT_CHANCE: float = 0.6
## Größenband der Dachbauteile in x und z.
const UNIT_SIZE_XZ := Vector2(0.8, 1.6)
## Höhenband der Dachbauteile.
const UNIT_HEIGHT := Vector2(0.5, 1.0)
## Abstand, den Bauteile vom Dachrand halten.
const ROOF_INSET: float = 1.0
## Wahrscheinlichkeit für einen Wassertank.
const TANK_CHANCE: float = 0.3
## Kantenlänge des Wassertanks.
const TANK_SIZE: float = 1.6
## Höhe des Wassertanks.
const TANK_HEIGHT: float = 1.4
## Bereich der Fenster-Seeds.
const SEED_RANGE: float = 1000.0
## Zonen, in denen Hochhäuser stehen. Niedrige Häuser entstehen separat im
## Wohnviertel (SuburbPlanner), Hallen und Höfe in ihren eigenen Zonen.
const BUILDING_ZONES: Array[int] = [ZoneMap.Zone.DOWNTOWN]


## Bebaut alle Grundstücke und liefert die Baupläne der Stadt.
## Mit Zonenkarte werden nur die Grundstücke der erlaubten Zonen bebaut.
static func plan(
	lots: Array[Rect2], rng: RandomNumberGenerator, zone_map: ZoneMap = null
) -> Array[BuildingSpec]:
	var result: Array[BuildingSpec] = []
	for lot: Rect2 in lots:
		if zone_map != null and not _is_in_zone(lot, zone_map):
			continue
		_fill_lot(lot, rng, result)
	return result


## Grundstückmittelpunkt liegt in einer Zone, die Hochhäuser erlaubt?
static func _is_in_zone(lot: Rect2, zone_map: ZoneMap) -> bool:
	return BUILDING_ZONES.has(zone_map.zone_at(lot.get_center()))


## Schiebt ein Grundstück spalten- und zeilenweise voll.
static func _fill_lot(lot: Rect2, rng: RandomNumberGenerator, result: Array[BuildingSpec]) -> void:
	var x: float = lot.position.x
	while lot.end.x - x >= MIN_SIZE:
		var near_column: bool = _is_near(Vector2(x, lot.get_center().y))
		var size_range: Vector2 = NEAR_SIZE if near_column else FAR_SIZE
		var w: float = minf(rng.randf_range(size_range.x, size_range.y), lot.end.x - x)
		var z: float = lot.position.y
		while lot.end.y - z >= MIN_SIZE:
			var d: float = minf(rng.randf_range(size_range.x, size_range.y), lot.end.y - z)
			var rect := Rect2(Vector2(x, z), Vector2(w, d))
			_fill_spot(rect, rng, result)
			z += d + rng.randf_range(GAP.x, GAP.y)
		x += w + rng.randf_range(GAP.x, GAP.y)


## Füllt einen Bauplatz: Gebäude, Brachfläche, Kran oder Tankstelle.
static func _fill_spot(
	rect: Rect2, rng: RandomNumberGenerator, result: Array[BuildingSpec]
) -> void:
	var roll := rng.randf()
	if roll < BuildingVariation.VACANT_CHANCE:
		return
	if roll < BuildingVariation.VACANT_CHANCE + BuildingVariation.CRANE_CHANCE:
		result.append(BuildingVariation.crane_site(rect, rng))
		return
	if (
		roll
		< (
			BuildingVariation.VACANT_CHANCE
			+ BuildingVariation.CRANE_CHANCE
			+ BuildingVariation.GAS_CHANCE
		)
	):
		result.append(BuildingVariation.gas_station(rect, rng))
		return
	var spec := _make_building(rect, rng)
	if spec.near or rng.randf() < FAR_FILL:
		result.append(spec)


## Kerngebiet, wenn der Punkt innerhalb des Radius' liegt (quadratisch).
static func _is_near(point: Vector2) -> bool:
	return maxf(absf(point.x), absf(point.y)) < NEAR_RADIUS


## Baut einen kompletten Bauplan für eine Grundfläche.
static func _make_building(rect: Rect2, rng: RandomNumberGenerator) -> BuildingSpec:
	var spec := BuildingSpec.new()
	spec.footprint = rect
	spec.near = _is_near(rect.get_center())
	spec.height = _pick_height(spec, rng)
	var base_index: int = rng.randi_range(0, NeonPalette.BUILDING_BASE.size() - 1)
	spec.base_color = NeonPalette.BUILDING_BASE[base_index]
	spec.window_seed = rng.randf() * SEED_RANGE
	spec.window_density = rng.randf_range(DENSITY.x, DENSITY.y)
	spec.full_lit = rng.randf() < FULL_LIT_CHANCE
	_maybe_setback(spec, rng)
	_pick_roof(spec, rng)
	BuildingVariation.pick_roof_form(spec, rng)
	BuildingVariation.maybe_wing(spec, rng)
	BuildingVariation.maybe_spire(spec, rng)
	return spec


## Höhe eines Gebäudes: im Kern gestaffelt, im Umland flachere Bänder.
static func _pick_height(spec: BuildingSpec, rng: RandomNumberGenerator) -> float:
	if not spec.near:
		return rng.randf_range(FAR_HEIGHT.x, FAR_HEIGHT.y)
	var h: float = rng.randf_range(NEAR_HEIGHT.x, NEAR_HEIGHT.y)
	if rng.randf() < TALL_CHANCE:
		h += rng.randf_range(TALL_EXTRA.x, TALL_EXTRA.y)
	var center: Vector2 = spec.footprint.get_center()
	var closeness: float = clampf(1.0 - center.length() / NEAR_RADIUS, 0.0, 1.0)
	return h + closeness * CENTER_BONUS


## Setzt ein zurückgesetztes Dachgeschoss, wenn der Körper hoch genug ist.
static func _maybe_setback(spec: BuildingSpec, rng: RandomNumberGenerator) -> void:
	if spec.height <= SETBACK_MIN_HEIGHT or rng.randf() >= SETBACK_CHANCE:
		return
	var scale := Vector2(
		rng.randf_range(SETBACK_SCALE.x, SETBACK_SCALE.y),
		rng.randf_range(SETBACK_SCALE.x, SETBACK_SCALE.y)
	)
	var size: Vector2 = spec.footprint.size * scale
	var center: Vector2 = spec.footprint.get_center()
	spec.setback = Rect2(center - size * 0.5, size)
	var max_h: float = maxf(SETBACK_HEIGHT_MIN, spec.height * SETBACK_HEIGHT_FACTOR)
	spec.setback_height = rng.randf_range(SETBACK_HEIGHT_MIN, max_h)
	spec.has_setback = true


## Antenne, Neonkante und Dachrequisiten; Requisiten nur im Kern.
static func _pick_roof(spec: BuildingSpec, rng: RandomNumberGenerator) -> void:
	spec.has_antenna = (spec.top_height() > ANTENNA_MIN_HEIGHT and rng.randf() < ANTENNA_CHANCE)
	spec.antenna_phase = rng.randf() * ANTENNA_CYCLE
	spec.neon_edge = rng.randf() < NEON_EDGE_CHANCE
	var neon_index: int = rng.randi_range(0, NeonPalette.NEON_COLORS.size() - 1)
	spec.neon_color = NeonPalette.NEON_COLORS[neon_index]
	if spec.near:
		_add_roof_units(spec, rng)


## Streut Dachbauteile und einen Wassertank auf die oberste Fläche.
static func _add_roof_units(spec: BuildingSpec, rng: RandomNumberGenerator) -> void:
	var top: Rect2 = spec.top_rect().grow(-ROOF_INSET)
	if top.size.x <= UNIT_SIZE_XZ.y or top.size.y <= UNIT_SIZE_XZ.y:
		return
	var y: float = spec.top_height()
	for _i: int in ROOF_UNIT_TRIES:
		if rng.randf() >= ROOF_UNIT_CHANCE:
			continue
		var s := Vector3(
			rng.randf_range(UNIT_SIZE_XZ.x, UNIT_SIZE_XZ.y),
			rng.randf_range(UNIT_HEIGHT.x, UNIT_HEIGHT.y),
			rng.randf_range(UNIT_SIZE_XZ.x, UNIT_SIZE_XZ.y)
		)
		var px: float = rng.randf_range(top.position.x, top.end.x - s.x)
		var pz: float = rng.randf_range(top.position.y, top.end.y - s.z)
		spec.roof_units.append(AABB(Vector3(px, y, pz), s))
	if rng.randf() >= TANK_CHANCE:
		return
	if top.size.x <= TANK_SIZE or top.size.y <= TANK_SIZE:
		return
	var tx: float = rng.randf_range(top.position.x, top.end.x - TANK_SIZE)
	var tz: float = rng.randf_range(top.position.y, top.end.y - TANK_SIZE)
	var tank_size := Vector3(TANK_SIZE, TANK_HEIGHT, TANK_SIZE)
	spec.tanks.append(AABB(Vector3(tx, y, tz), tank_size))
