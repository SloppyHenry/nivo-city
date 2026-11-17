extends "res://tests/test_case.gd"
## Tests für PlantPlanner, PlantAssets und PlantProps (A2.3).

## Toleranz beim Lückentest (±1 mm gefordert, ±1 cm gerechnet).
const EPS: float = 0.01


## Großer Stadtnetz mit Zonenkarte, wie in den Laternen-Tests.
func _big() -> RoadNetwork:
	var cfg := CityConfig.new()
	cfg.grid_count = 17
	cfg.half_extent = 452.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	return RoadNetwork.build(cfg, ZonePlanner.plan(cfg, rng))


## Die Planung ist deterministisch: gleicher Seed, gleiche Pflanzen.
func test_plan_is_deterministic() -> void:
	var net := _big()
	var a := PlantPlanner.plan(net, _rng(11))
	var b := PlantPlanner.plan(net, _rng(11))
	assert_eq(a.size(), b.size(), "Gleiche Anzahl bei gleichem Seed")
	for i: int in a.size():
		assert_eq(a[i].prop, b[i].prop, "Gleicher Typ %d" % i)
		assert_almost_eq(a[i].position.x, b[i].position.x, EPS, "Gleiche x %d" % i)


## Heckenring ohne Lücken: aufeinanderfolgende gerade Module einer Seite
## liegen exakt modul_laenge_m (2 m) auseinander (±1 mm), Ecken sitzen an
## den Ring-Ecken (A2.3-Kriterium).
func test_hedge_ring_without_gaps() -> void:
	var net := _big()
	var specs := PlantPlanner.plan(net, _rng(23))
	var zones: ZoneMap = net.zones
	# Ein Park-Fach finden und seinen Ring prüfen.
	for col: int in zones.columns:
		for row: int in zones.rows:
			if zones.zone_at_cell(col, row) != ZoneMap.Zone.PARK:
				continue
			var slab: Rect2 = PlantPlanner._slab_rect(net, zones, col, row)
			var lot: Rect2 = slab.grow(-net.config.sidewalk_width)
			var rect: Rect2 = lot.grow(PlantPlanner.HEDGE_INSET)
			_check_ring_side(specs, rect, true)
			_check_ring_side(specs, rect, false)
			_check_corners(specs, rect)
			return
	assert_true(false, "Kein Park-Fach in der Zonenkarte")


## Unterseite (z = rect.position.y) bzw. linke Seite des Rings lückenlos.
func _check_ring_side(specs: Array[PlantPlanner.Spec], rect: Rect2, bottom: bool) -> void:
	var line: Array[PlantPlanner.Spec] = []
	for s: PlantPlanner.Spec in specs:
		if s.prop != "hecke_gerade":
			continue
		var in_rect: bool = (
			s.position.x >= rect.position.x - EPS and s.position.x <= rect.end.x + EPS
		)
		var on_side: bool = (
			absf(s.position.z - rect.position.y) < EPS
			if bottom
			else absf(s.position.x - rect.position.x) < EPS
		)
		if on_side and in_rect:
			line.append(s)
	assert_true(line.size() >= 2, "Genug gerade Module auf einer Seite")
	line.sort_custom(
		func(a: PlantPlanner.Spec, b: PlantPlanner.Spec) -> bool:
			return a.position.x < b.position.x if bottom else a.position.z < b.position.z
	)
	for i: int in range(1, line.size()):
		var d: float = (
			absf(line[i].position.x - line[i - 1].position.x)
			if bottom
			else absf(line[i].position.z - line[i - 1].position.z)
		)
		assert_almost_eq(d, PlantAssets.module_length("hecke_gerade"), 0.001, "Lücke ±1 mm")


## An allen vier Ring-Ecken sitzt ein hecke_ecke (±1 mm).
func _check_corners(specs: Array[PlantPlanner.Spec], rect: Rect2) -> void:
	var corners: Array[Vector2] = [
		rect.position,
		Vector2(rect.end.x, rect.position.y),
		rect.end,
		Vector2(rect.position.x, rect.end.y)
	]
	for c: Vector2 in corners:
		var found := false
		for s: PlantPlanner.Spec in specs:
			if (
				s.prop == "hecke_ecke"
				and Vector2(s.position.x, s.position.z).distance_to(c) < 0.001
			):
				found = true
		assert_true(found, "Ecke bei %s fehlt" % str(c))


## Keine Hecke auf der Fahrbahn; Rasenplatten liegen im Park-Fach.
func test_plants_off_road() -> void:
	var net := _big()
	var specs := PlantPlanner.plan(net, _rng(31))
	var hw: float = net.config.road_half_width
	var lawns := 0
	for s: PlantPlanner.Spec in specs:
		var p := Vector2(s.position.x, s.position.z)
		for x: float in net.road_lines_x:
			assert_true(absf(p.x - x) > hw, "Pflanze nicht auf der Fahrbahn")
		for z: float in net.road_lines_z:
			assert_true(absf(p.y - z) > hw, "Pflanze nicht auf der Fahrbahn")
		if s.prop.contains("rasen") or s.prop == "moos_platte":
			lawns += 1
	assert_true(lawns > 100, "Rasenplatten in den Parks")


## anschluss der Heckenmodule kommt als geparstes JSON aus den extras.
func test_anschluss_from_extras() -> void:
	var straight: Array = PlantAssets.anschluss("hecke_gerade")
	assert_eq(straight.size(), 2, "gerade verbindet beide Seiten")
	assert_true(straight.has("x-") and straight.has("x+"), "x- und x+ offen")
	var end: Array = PlantAssets.anschluss("hecke_ende")
	assert_eq(end, ["x-"], "Ende nur links offen")
	assert_almost_eq(PlantAssets.module_length("hecke_gerade"), 2.0, EPS, "Modul 2 m")


## Der Renderer baut je Typ einen Viertel-Batch; Büschel in Stufe Nah.
func test_renderer_roles() -> void:
	var net := _big()
	var plants := PlantProps.new()
	plants.build(net, _rng(3))
	assert_true(plants.get_child_count() > 0, "Pflanzen-Batches vorhanden")
	for child: Node in plants.get_children():
		assert_true(child.name.begins_with("Plant_"), "Batch heißt Plant_*")
		assert_eq(
			(child as QuarterBatchNode)._role,
			PlantProps._near_role(child.name.trim_prefix("Plant_")),
			"Rolle je Typ"
		)
	plants.queue_free()


## Ein frischer Zufallsgenerator mit Seed.
func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng
