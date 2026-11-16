extends "res://tests/test_case.gd"
## Tests für LandscapePlanner (W3.1): reproduzierbarer Kachel-Inhalt nach der
## Seed-Regel, Wälder in zwei Höhen, Feldstreifen in stripe_angle, Hecken an
## Wiesen, Raster-Kacheln bleiben leer.

const MAP_PATH := "res://resources/world/world_map.json"
const EPS := 0.02

var _ctx: LandscapePlanner.Ctx = null


## Karte einmal laden (nur gelesen) und den Planungs-Kontext aufsetzen.
func before_each() -> void:
	if _ctx == null:
		_ctx = LandscapePlanner.Ctx.new()
		_ctx.data = WorldMapData.load_file(MAP_PATH)
		_ctx.uses = LandUseMap.from_map(_ctx.data)
		_ctx.field = HeightField.load_file()
	assert_true(
		_ctx.data != null and _ctx.uses != null and _ctx.field != null, "Kartendaten fehlen."
	)


## Plan einer Kachel ohne Straßenkorridor.
func _plan(tx: int, tz: int, detail: float = 1.0) -> LandscapePlanner.Plan:
	return LandscapePlanner.plan_tile(_ctx, tx, tz, detail)


## Die Feldzone, in der (x, z) liegt; null wenn keine.
func _field_zone_at(x: float, z: float) -> WorldMapTypes.LandUseZone:
	for zone: WorldMapTypes.LandUseZone in _ctx.data.land_use:
		if zone.kind == &"field" and Geometry2D.is_point_in_polygon(Vector2(x, z), zone.polygon):
			return zone
	return null


## Abstand eines Punkts zum nächsten Punkt des Polygonrands.
func _dist_to_poly(p: Vector2, polygon: PackedVector2Array) -> float:
	var best := 1.0e9
	for i: int in polygon.size():
		var a := polygon[i]
		var b := polygon[(i + 1) % polygon.size()]
		best = minf(best, Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p))
	return best


## Winkeldifferenz modulo 180° (Streifen haben keine Richtung).
func _angle_diff(a: float, b: float) -> float:
	var d := fposmod(a - b, PI)
	return minf(d, PI - d)


## Kachel-Ursprung und Seed: Formel aus Abschnitt 3, nur von der Kachel abhängig.
func test_tile_origin_and_seed() -> void:
	assert_eq(LandscapePlanner.tile_origin(14, -5), Vector2(3584.0, -1280.0), "Ursprung")
	assert_eq(
		LandscapePlanner.seed_of(14, -5), 9001 + 14 * 73856093 + (-5) * 19349663, "Seed-Formel"
	)
	assert_true(
		LandscapePlanner.seed_of(14, -5) != LandscapePlanner.seed_of(15, -5), "andere Kachel"
	)


## Gleiche Kachel zweimal geplant: identischer Inhalt (freigegebene Kachel
## kommt identisch zurück).
func test_same_tile_same_plan() -> void:
	var a := _plan(14, -5)
	var b := _plan(14, -5)
	assert_eq(a.trunks.size(), b.trunks.size(), "Stämme gleich")
	assert_eq(a.crowns.size(), b.crowns.size(), "Kronen gleich")
	assert_eq(a.boxes.size(), b.boxes.size(), "Kisten gleich")
	assert_eq(a.clearings, b.clearings, "Lichtungen gleich")
	if not a.trunks.is_empty():
		assert_eq(a.trunks[0], b.trunks[0], "erster Stamm identisch")


## Dunkelwald-Kachel: Bäume in zwei Höhen, innerhalb der Kachel, auf dem Gelände.
func test_forest_tile_has_trees() -> void:
	assert_eq(_ctx.uses.use_at(3700.0, -1150.0), LandUseMap.Use.FOREST, "Punkt ist Wald")
	var plan := _plan(14, -5)
	assert_true(plan.trunks.size() > 20, "genug Bäume: %d" % plan.trunks.size())
	assert_eq(plan.trunks.size(), plan.crowns.size(), "je Baum eine Krone")
	var origin := LandscapePlanner.tile_origin(14, -5)
	for i: int in plan.trunks.size():
		var t: Transform3D = plan.trunks[i]
		assert_true(t.origin.x >= origin.x - 3.0 and t.origin.x <= origin.x + 259.0, "x in Kachel")
		assert_true(t.origin.z >= origin.y - 3.0 and t.origin.z <= origin.y + 259.0, "z in Kachel")
		var h: float = t.basis.get_scale().y
		assert_true(h >= 6.0 and h <= 14.0, "Höhe 6..14: %.1f" % h)
		var ground: float = _ctx.field.world_y(t.origin.x, t.origin.z)
		assert_almost_eq(t.origin.y - h * 0.5, ground, 0.01, "Stamm steht auf dem Gelände")
		var cc: Color = plan.crown_colors[i]
		assert_true(
			cc == NeonPalette.TREE_LEAF or cc == NeonPalette.TREE_LEAF_ALT,
			"Kronenfarbe aus Palette"
		)
	assert_true(plan.clearings.size() >= 2 and plan.clearings.size() <= 4, "2..4 Lichtungen")
	for t: Transform3D in plan.trunks:
		for c: Vector2 in plan.clearings:
			assert_true(
				Vector2(t.origin.x, t.origin.z).distance_to(c) >= 10.0, "keine Bäume in Lichtung"
			)


## Der Detailfaktor skaliert die Baumdichte: fern deutlich weniger Bäume.
func test_detail_scales_density() -> void:
	var near := _plan(15, -5, 1.0)
	var far := _plan(15, -5, 0.3)
	assert_true(
		far.trunks.size() < near.trunks.size(),
		"fern weniger Bäume: %d vs %d" % [far.trunks.size(), near.trunks.size()]
	)


## Kornebene-Kachel: Streifen in stripe_angle, Gräben und Heuballen auf dem Feld.
func test_field_tile_stripes_ditches_bales() -> void:
	assert_eq(_ctx.uses.use_at(2400.0, 1900.0), LandUseMap.Use.FIELD, "Punkt ist Feld")
	var zone := _field_zone_at(2400.0, 1900.0)
	assert_true(zone != null, "Feldzone gefunden")
	var plan := _plan(9, 7)
	var plan2 := _plan(10, 7)
	var stripes := 0
	var ditches := 0
	var bales := 0
	for p: LandscapePlanner.Plan in [plan, plan2]:
		for i: int in p.boxes.size():
			var c: Color = p.box_colors[i]
			if c == NeonPalette.HAY:
				bales += 1
			elif c == NeonPalette.WATER_EDGE:
				ditches += 1
			else:
				stripes += 1
				var t: Transform3D = p.boxes[i]
				var yaw := atan2(t.basis.z.x, t.basis.z.z)
				var want := atan2(
					cos(deg_to_rad(zone.stripe_angle)), sin(deg_to_rad(zone.stripe_angle))
				)
				assert_almost_eq(_angle_diff(yaw, want), 0.0, EPS, "Streifenwinkel = stripe_angle")
	assert_true(stripes > 10, "genug Streifen: %d" % stripes)
	assert_true(ditches > 0, "mindestens ein Graben: %d" % ditches)
	assert_true(bales > 0, "mindestens ein Heuballen: %d" % bales)


## Wiesen-Kachel: Hecken stehen auf Wiese-Zellen und auf dem Gelände.
func test_meadow_tile_hedges() -> void:
	assert_eq(_ctx.uses.use_at(4750.0, 450.0), LandUseMap.Use.MEADOW, "Punkt ist Wiese")
	var plan := _plan(18, 1)
	var origin := LandscapePlanner.tile_origin(18, 1)
	var zone: WorldMapTypes.LandUseZone = null
	for z: WorldMapTypes.LandUseZone in _ctx.data.land_use:
		if z.kind == &"meadow" and LandscapeFields.poly_touches(z.polygon, origin):
			zone = z
	assert_true(zone != null, "Wiesenzone an der Kachel")
	var hedges := 0
	for i: int in plan.boxes.size():
		if plan.box_colors[i] == NeonPalette.HEDGE:
			hedges += 1
			var t: Transform3D = plan.boxes[i]
			var center := Vector2(t.origin.x, t.origin.z)
			assert_true(_dist_to_poly(center, zone.polygon) < 4.0, "Hecke am Wiesenrand")
			assert_almost_eq(
				t.origin.y, _ctx.field.world_y(t.origin.x, t.origin.z) + 0.55, 0.01, "Heckenhöhe"
			)
	assert_true(hedges > 5, "genug Hecken: %d" % hedges)


## Raster-Kachel: kein Landschafts-Inhalt (Bezirk, nicht Wald/Feld/Wiese).
func test_grid_tile_stays_empty() -> void:
	assert_eq(_ctx.uses.use_at(100.0, 100.0), LandUseMap.Use.DISTRICT, "Punkt ist Bezirk")
	var plan := _plan(0, 0)
	assert_true(plan.trunks.is_empty() and plan.boxes.is_empty(), "Raster ohne Inhalt")
