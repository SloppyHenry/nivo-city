extends "res://tests/test_case.gd"
## Tests für TreePlanner, TreeAssets und TreeProps (A2.2).

## Toleranz beim Abstandsvergleich.
const EPS: float = 0.01


## Großer Stadtnetz mit Zonenkarte, wie in den Laternen-Tests.
func _big() -> RoadNetwork:
	var cfg := CityConfig.new()
	cfg.grid_count = 17
	cfg.half_extent = 452.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	return RoadNetwork.build(cfg, ZonePlanner.plan(cfg, rng))


## Die Planung ist deterministisch: gleicher Seed, gleiche Bäume.
func test_plan_is_deterministic() -> void:
	var net := _big()
	var graph := SidewalkGraph.build(net)
	var lamps: Array[Vector3] = LampLayout.build(net).positions
	var a := TreePlanner.plan(net, graph, lamps, _rng(11))
	var b := TreePlanner.plan(net, graph, lamps, _rng(11))
	assert_eq(a.size(), b.size(), "Gleiche Anzahl bei gleichem Seed")
	for i: int in a.size():
		assert_eq(a[i].species, b[i].species, "Gleiche Art %d" % i)
		assert_almost_eq(a[i].position.x, b[i].position.x, EPS, "Gleiche x %d" % i)
		assert_almost_eq(a[i].position.z, b[i].position.z, EPS, "Gleiche z %d" % i)


## Je zwei Bäume halten 1.5 × max(krone_radius_m) Abstand (A2.2-Kriterium).
func test_min_crown_distance() -> void:
	var net := _big()
	var graph := SidewalkGraph.build(net)
	var lamps: Array[Vector3] = LampLayout.build(net).positions
	var specs := TreePlanner.plan(net, graph, lamps, _rng(23))
	assert_true(specs.size() > 50, "Genug Bäume geplant")
	for i: int in specs.size():
		for j: int in range(i + 1, specs.size()):
			var need: float = (
				TreePlanner.CROWN_FACTOR
				* maxf(
					TreeAssets.krone_radius(specs[i].species),
					TreeAssets.krone_radius(specs[j].species)
				)
			)
			var d: float = Vector2(specs[i].position.x, specs[i].position.z).distance_to(
				Vector2(specs[j].position.x, specs[j].position.z)
			)
			assert_true(d >= need - EPS, "Abstand %d-%d: %.2f >= %.2f" % [i, j, d, need])


## Straßenbäume stehen nur im Kern und seitlich der Straßenmittellinie.
func test_street_trees_in_downtown_beside_roads() -> void:
	var net := _big()
	var graph := SidewalkGraph.build(net)
	var specs := TreePlanner.plan(net, graph, [], _rng(5))
	var street: int = 0
	for spec: TreePlanner.Spec in specs:
		if spec.species != TreePlanner.STREET_SPECIES and spec.species != TreePlanner.NEON_SPECIES:
			continue
		street += 1
		var zone: int = net.zones.zone_at(Vector2(spec.position.x, spec.position.z))
		assert_eq(zone, ZoneMap.Zone.DOWNTOWN, "Straßenbaum nur im Kern")
		var on_road_side := false
		# Baum steht CURB_OFFSET hinter dem Bordstein, also hw + CURB_OFFSET
		# von der Straßenmittellinie.
		var off: float = net.config.road_half_width + TreePlanner.CURB_OFFSET
		for x: float in net.road_lines_x:
			if absf(absf(spec.position.x - x) - off) < EPS:
				on_road_side = true
		for z: float in net.road_lines_z:
			if absf(absf(spec.position.z - z) - off) < EPS:
				on_road_side = true
		assert_true(on_road_side, "Straßenbaum seitlich der Straße")
	assert_true(street > 0, "Es gibt Straßenbäume")


## krone_radius_m kommt aus den GLB-extras (strassenbaum 1.83 m ±1 cm).
func test_crown_radius_from_extras() -> void:
	assert_almost_eq(
		TreeAssets.krone_radius("strassenbaum"), 1.83, EPS, "strassenbaum krone_radius_m"
	)
	assert_almost_eq(TreeAssets.krone_radius("platane"), 2.68, EPS, "platane krone_radius_m")


## Das Baum-Mesh trägt auf Kronen-/Lichter-Oberflächen den Wind-Shader.
func test_tree_mesh_has_wind_surfaces() -> void:
	var mesh: ArrayMesh = TreeAssets.mesh("linde")
	assert_true(mesh.get_surface_count() > 0, "Mesh vorhanden")
	var wind_surfaces := 0
	for s: int in mesh.get_surface_count():
		var mat: Material = mesh.surface_get_material(s)
		if mat is ShaderMaterial and (mat as ShaderMaterial).shader == PlantMaterial.SHADER:
			wind_surfaces += 1
	assert_true(wind_surfaces > 0, "Mindestens eine Wind-Oberfläche (Krone)")


## Der Renderer baut je Art einen Viertel-Batch.
func test_renderer_builds_species_batches() -> void:
	var net := _big()
	var graph := SidewalkGraph.build(net)
	var trees := TreeProps.new()
	trees.build(net, graph, [], null, _rng(3))
	assert_true(trees.get_child_count() > 0, "Baum-Batches vorhanden")
	var saw_street := false
	for child: Node in trees.get_children():
		if child.name.begins_with("TreeFar_"):
			assert_true(child is FarBatchNode, "Fern-Batch ist ein FarBatchNode")
			continue
		assert_true(child.name.begins_with("Tree_"), "Batch heißt Tree_*")
		if child.name == "Tree_strassenbaum":
			saw_street = true
	assert_true(saw_street, "Straßenbäume gerendert")
	trees.queue_free()


## Ein frischer Zufallsgenerator mit Seed.
func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


## Fern-Stufe (B16): mesh_far ist grober als das Nah-Mesh, fern_ab aus lod_json.
func test_far_mesh_and_far_ab() -> void:
	var near := TreeAssets.mesh("ahorn")
	var far := TreeAssets.mesh_far("ahorn")
	assert_true(far.get_surface_count() > 0, "Fern-Mesh vorhanden")
	assert_true(
		(
			far.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()
			< near.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()
		),
		"Fern-Mesh hat weniger Eckpunkte"
	)
	assert_eq(TreeAssets.fern_ab("ahorn"), 55.0, "fern_ab_m aus lod_json")


## Der Renderer baut je Art neben dem Nah-Batch einen Fern-Batch (TreeFar_*).
func test_renderer_builds_far_batches() -> void:
	var net := _big()
	var trees := TreeProps.new()
	trees.build(net, SidewalkGraph.build(net), [], null, _rng(3))
	var far := 0
	for child: Node in trees.get_children():
		if child.name.begins_with("TreeFar_"):
			far += 1
			assert_true(child is FarBatchNode, "Fern-Batch ist ein FarBatchNode")
	assert_true(far > 0, "Mindestens ein Fern-Batch")
	trees.queue_free()
