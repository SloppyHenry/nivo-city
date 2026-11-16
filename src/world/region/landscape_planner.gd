class_name LandscapePlanner
extends RefCounted
## Reiner Planer für den Landschafts-Inhalt einer 256-m-Kachel (W3.1): Wälder
## als Voxel-Bäume in zwei Höhen (Dichte fällt zum Waldrand ab), Lichtungen und
## Hochsitze am Waldrand. Felder und Wiesen geplant [LandscapeFields].
##
## Der Inhalt hängt nur von den Kartendaten und der Kachelkoordinate ab
## (eigener RNG-Seed pro Kachel, Abschnitt 3 des Auftrags). [detail] skaliert
## nur die Baumdichte (nah 1.0 … fern 0.4) und ist kein Zufall.

const TILE := 256.0
const SEED_BASE := 9001
## Rasterweite der Baumsuche pro Kachel (m).
const TREE_STEP := 8.0
## Obere Grenze der Kisten-Props je Kachel.
const BOX_CAP := 900
## Lichtungsradius (m); Bäume halten Abstand zu Lichtungsmittelpunkten.
const CLEARING_RADIUS := 10.0


## Gemeinsame Lese-Quellen einer Kachelplanung: Karte, Landnutzung, Höhenfeld,
## Straßenkorridor (null = keine Straßen). Spart Parameter in den Planern.
class Ctx:
	extends RefCounted
	var data: WorldMapData = null
	var uses: LandUseMap = null
	var field: HeightField = null
	var corridor: RoadCorridor = null


## Der geplante Inhalt einer Kachel: Kisten-Props mit Farbe sowie Stämme/Kronen.
class Plan:
	extends RefCounted
	var boxes: Array[Transform3D] = []
	var box_colors: Array[Color] = []
	var trunks: Array[Transform3D] = []
	var crowns: Array[Transform3D] = []
	var crown_colors: Array[Color] = []
	## Lichtungsmittelpunkte der Kachel (für Tests sichtbar).
	var clearings: Array[Vector2] = []


## Der Kachel-RNG-Seed nach Abschnitt 3: nur aus der Kachelkoordinate.
static func seed_of(tx: int, tz: int) -> int:
	return SEED_BASE + tx * 73856093 + tz * 19349663


## Der Kachel-Ursprung zu den Kachelindizes.
static func tile_origin(tx: int, tz: int) -> Vector2:
	return Vector2(float(tx) * TILE, float(tz) * TILE)


## Plant eine Kachel: Wald, Wiesen-Hecken, Felder. [detail] skaliert die Dichte.
static func plan_tile(ctx: Ctx, tx: int, tz: int, detail: float) -> Plan:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_of(tx, tz)
	var plan := Plan.new()
	var origin := tile_origin(tx, tz)
	_plan_forest(plan, ctx, origin, rng, detail)
	LandscapeFields.plan_meadows(plan, ctx, origin, rng)
	LandscapeFields.plan_fields(plan, ctx, origin, rng)
	return plan


## Wälder: Baumsuche auf einem 8-m-Raster, Dichte fällt zum Waldrand ab;
## Lichtungen und Straßen bleiben frei; am Rand gelegentlich ein Hochsitz.
static func _plan_forest(
	plan: Plan, ctx: Ctx, origin: Vector2, rng: RandomNumberGenerator, detail: float
) -> void:
	var uses := ctx.uses
	var field := ctx.field
	var clearings: Array[Vector2] = []
	for i: int in rng.randi_range(2, 4):
		clearings.append(origin + Vector2(rng.randf() * TILE, rng.randf() * TILE))
	plan.clearings = clearings
	var hides := 0
	var steps := int(TILE / TREE_STEP) + 1
	for gz: int in steps:
		for gx: int in steps:
			var p := (
				origin
				+ Vector2(
					float(gx) * TREE_STEP + rng.randf_range(-2.0, 2.0),
					float(gz) * TREE_STEP + rng.randf_range(-2.0, 2.0)
				)
			)
			if uses.use_at(p.x, p.y) != LandUseMap.Use.FOREST:
				continue
			if ctx.corridor != null and ctx.corridor.weight_at(p.x, p.y) > 0.3:
				continue
			if _in_clearing(clearings, p):
				continue
			var density: float = (0.25 if _is_forest_edge(uses, p) else 0.9) * detail
			if rng.randf() > density:
				continue
			_add_tree(plan, field, p, rng)
			if hides < 3 and _is_forest_edge(uses, p) and detail > 0.5 and rng.randf() < 0.06:
				_add_hide(plan, field, p, rng)
				hides += 1


## Ein Voxel-Baum in einer von zwei Höhen: Stamm plus Krone.
static func _add_tree(
	plan: Plan, field: HeightField, p: Vector2, rng: RandomNumberGenerator
) -> void:
	var y := field.world_y(p.x, p.y)
	var tall := rng.randf() < 0.35
	var h := rng.randf_range(10.0, 14.0) if tall else rng.randf_range(6.0, 9.0)
	var basis := Basis.from_euler(Vector3(0.0, rng.randf() * TAU, 0.0))
	plan.trunks.append(
		Transform3D(basis.scaled_local(Vector3(0.5, h, 0.5)), Vector3(p.x, y + h * 0.5, p.y))
	)
	var crown_w := rng.randf_range(2.8, 3.6) if tall else rng.randf_range(2.2, 3.0)
	var crown_h := rng.randf_range(2.2, 3.0)
	plan.crowns.append(
		Transform3D(
			basis.scaled_local(Vector3(crown_w, crown_h, crown_w)), Vector3(p.x, y + h - 0.5, p.y)
		)
	)
	plan.crown_colors.append(
		NeonPalette.TREE_LEAF if rng.randf() < 0.7 else NeonPalette.TREE_LEAF_ALT
	)


## Ein Hochsitz: vier Stelzen, Plattform und Dach als Kisten.
static func _add_hide(
	plan: Plan, field: HeightField, p: Vector2, rng: RandomNumberGenerator
) -> void:
	var y := field.world_y(p.x, p.y)
	var basis := Basis.from_euler(Vector3(0.0, rng.randf() * TAU, 0.0))
	for dx: float in [-0.8, 0.8]:
		for dz: float in [-0.8, 0.8]:
			var leg := basis * Vector3(dx, 0.0, dz)
			plan.boxes.append(
				Transform3D(
					basis.scaled_local(Vector3(0.25, 3.2, 0.25)), Vector3(p.x, y + 1.6, p.y) + leg
				)
			)
			plan.box_colors.append(NeonPalette.TREE_TRUNK)
	plan.boxes.append(
		Transform3D(basis.scaled_local(Vector3(2.2, 0.25, 2.2)), Vector3(p.x, y + 3.3, p.y))
	)
	plan.box_colors.append(NeonPalette.STONE)
	plan.boxes.append(
		Transform3D(basis.scaled_local(Vector3(2.6, 0.2, 2.6)), Vector3(p.x, y + 4.3, p.y))
	)
	plan.box_colors.append(NeonPalette.METAL_DARK)


## Liegt [p] in einer Lichtung?
static func _in_clearing(clearings: Array[Vector2], p: Vector2) -> bool:
	for c: Vector2 in clearings:
		if p.distance_to(c) < CLEARING_RADIUS:
			return true
	return false


## Waldrand: mindestens eine Nachbarzelle ist kein Wald.
static func _is_forest_edge(uses: LandUseMap, p: Vector2) -> bool:
	for dx: int in [-1, 0, 1]:
		for dz: int in [-1, 0, 1]:
			if dx == 0 and dz == 0:
				continue
			var q := Vector2(p.x + float(dx) * LandUseMap.CELL, p.y + float(dz) * LandUseMap.CELL)
			if uses.use_at(q.x, q.y) != LandUseMap.Use.FOREST:
				return true
	return false
