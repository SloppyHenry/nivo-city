class_name TreeProps
extends Node3D
## GLB-Bäume der Stadt (A2.2): je Art ein MultiMesh je Viertelrechteck
## (PropInstancer.quarter_transforms) mit dem wind-bewussten Mesh aus
## [TreeAssets]; die Drehung je Baum ist zufällig (Wind-Phasenversatz).
## Echte Lichter leuchtender Bäume laufen nur über das [LightBudget].

## Arten, deren Lichtpunkt als echte Lichtquelle dient (über LightBudget).
const LIT_SPECIES: PackedStringArray = ["neonbaum", "strassenbaum"]


## Baut alle Bäume; [budget] bekommt die Lichtpunkte der leuchtenden Arten.
func build(
	network: RoadNetwork,
	graph: SidewalkGraph,
	lamps: Array[Vector3],
	budget: LightBudget,
	rng: RandomNumberGenerator
) -> void:
	for child: Node in get_children():
		child.queue_free()
	var specs := TreePlanner.plan(network, graph, lamps, rng)
	var by_species: Dictionary = {}
	for spec: TreePlanner.Spec in specs:
		if not by_species.has(spec.species):
			by_species[spec.species] = [] as Array[Transform3D]
		var rot := Basis.from_euler(Vector3(0.0, spec.yaw, 0.0))
		(by_species[spec.species] as Array[Transform3D]).append(Transform3D(rot, spec.position))
	for species: String in by_species:
		var batch := PropInstancer.quarter_transforms(
			"Tree_%s" % species,
			TreeAssets.mesh(species),
			by_species[species],
			PropInstancer.EMPTY_COLORS,
			PropInstancer.EMPTY_CUSTOMS,
			network.config.block_spacing,
			_role_for(species)
		)
		var far_ab: float = TreeAssets.fern_ab(species)
		if far_ab > 0.0:
			batch.end_override = far_ab
		add_child(batch)
		_add_far(species, by_species[species], far_ab, network.config.block_spacing)
	_add_lit_sources(specs, budget)


## Fern-Stufe (B16): grobes `_fern`-Mesh ab [far_ab] bis Mittel.
func _add_far(
	species: String, transforms: Array[Transform3D], far_ab: float, spacing: float
) -> void:
	if far_ab <= 0.0:
		return
	var far_mesh := TreeAssets.mesh_far(species)
	if far_mesh.get_surface_count() == 0:
		return
	var far := PropInstancer.far_transforms(
		"TreeFar_%s" % species, far_mesh, transforms, spacing, far_ab, QuarterBatchNode.ROLE_MID
	)
	far.disable_shadows()
	add_child(far)


## Sichtstufe je Art: alle Stadtbäume bis Mittel.
static func _role_for(_species: String) -> int:
	return QuarterBatchNode.ROLE_MID


## Lichtpunkte der leuchtenden Baumarten an das LightBudget melden (A2.2).
static func _add_lit_sources(specs: Array[TreePlanner.Spec], budget: LightBudget) -> void:
	if budget == null:
		return
	var sources: Array[Vector3] = []
	var colors: Array[Color] = []
	for spec: TreePlanner.Spec in specs:
		if not LIT_SPECIES.has(spec.species):
			continue
		sources.append(spec.position + TreeAssets.light_offset(spec.species))
		colors.append(NeonPalette.LAMP_WARM)
	if not sources.is_empty():
		budget.add_sources(sources, colors)
