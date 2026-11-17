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


## Keine Pflanze auf der Fahrbahn; in der Vorstadt stehen Vorgärten.
func test_plants_off_road() -> void:
	var net := _big()
	var specs := PlantPlanner.plan(net, _rng(31))
	var hw: float = net.config.road_half_width
	assert_true(specs.size() > 50, "Vorgarten-Pflanzen in der Vorstadt")
	for s: PlantPlanner.Spec in specs:
		var p := Vector2(s.position.x, s.position.z)
		for x: float in net.road_lines_x:
			assert_true(absf(p.x - x) > hw, "Pflanze nicht auf der Fahrbahn")
		for z: float in net.road_lines_z:
			assert_true(absf(p.y - z) > hw, "Pflanze nicht auf der Fahrbahn")


## anschluss der Heckenmodule kommt als geparstes JSON aus den extras.
func test_anschluss_from_extras() -> void:
	var straight: Array = PlantAssets.anschluss("hecke_gerade")
	assert_eq(straight.size(), 2, "gerade verbindet beide Seiten")
	assert_true(straight.has("x-") and straight.has("x+"), "x- und x+ offen")
	var end: Array = PlantAssets.anschluss("hecke_ende")
	assert_eq(end, ["x-"], "Ende nur links offen")
	assert_almost_eq(PlantAssets.module_length("hecke_gerade"), 2.0, EPS, "Modul 2 m")


## Kleine Pflanzen-Batches werfen keinen Schatten (T3.1); Baumbatches schon.
func test_plant_batches_cast_no_shadow() -> void:
	var net := _big()
	var plants := PlantProps.new()
	plants.build(net, _rng(3))
	assert_true(plants.get_child_count() > 0, "Pflanzen-Batches vorhanden")
	for child: Node in plants.get_children():
		for quarter: Node in child.get_children():
			assert_eq(
				(quarter as GeometryInstance3D).cast_shadow,
				GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
				"Pflanzen-Batch ohne Schatten"
			)
	plants.queue_free()


## Der Renderer baut je Typ einen Viertel-Batch; Büschel in Stufe Nah.
func test_renderer_roles() -> void:
	var net := _big()
	var plants := PlantProps.new()
	plants.build(net, _rng(3))
	assert_true(plants.get_child_count() > 0, "Pflanzen-Batches vorhanden")
	for child: Node in plants.get_children():
		if child.name.begins_with("PlantFar_"):
			assert_true(child is FarBatchNode, "Fern-Batch ist ein FarBatchNode")
			continue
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
