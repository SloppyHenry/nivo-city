class_name PlantProps
extends Node3D
## GLB-Pflanzen der Stadt (A2.3): je Typ ein MultiMesh je Viertelrechteck
## (PropInstancer.quarter_transforms) mit dem wind-bewussten Mesh aus
## [PlantAssets], dazu die Fern-Stufe ab lod_json.fern_ab_m (B16, E1 T3.2).
## Kleinkram (Gras, Büsche, Beete) nur bis 30 m und dicht bis 15 m (T3.3),
## Hecken und Platten auch weiter.

## Sichtende des Kleinkrams (T3.3): dicht bis zur Hälfte, Band bis 30 m.
const NEAR_END: float = 30.0
## Kleinkram bekommt keine Fern-Stufe: im Band 20–30 m wären die groben
## Fern-Meshes zu sichtbar (Look ±5 %). Er fällt bei 30 m komplett aus.
const NEAR_HAS_FAR := false


## Baut alle Pflanzen; [rng] steuert die deterministische Verteilung.
func build(network: RoadNetwork, rng: RandomNumberGenerator) -> void:
	for child: Node in get_children():
		child.queue_free()
	var specs := PlantPlanner.plan(network, rng)
	var by_prop: Dictionary = {}
	for spec: PlantPlanner.Spec in specs:
		if not by_prop.has(spec.prop):
			by_prop[spec.prop] = [] as Array[Transform3D]
		var rot := Basis.from_euler(Vector3(0.0, spec.yaw, 0.0)).scaled(
			Vector3(spec.scale, 1.0, spec.scale)
		)
		(by_prop[spec.prop] as Array[Transform3D]).append(Transform3D(rot, spec.position))
	for prop: String in by_prop:
		var role: int = _near_role(prop)
		var batch := PropInstancer.quarter_transforms(
			"Plant_%s" % prop,
			_mesh_for(prop),
			by_prop[prop],
			PropInstancer.EMPTY_COLORS,
			PropInstancer.EMPTY_CUSTOMS,
			network.config.block_spacing,
			role
		)
		var far_ab: float = PlantAssets.fern_ab(prop)
		if role == QuarterBatchNode.ROLE_NEAR:
			batch.end_override = NEAR_END
			batch.fade_margin = NEAR_END * 0.5
		elif far_ab > 0.0:
			batch.end_override = far_ab
		batch.disable_shadows()
		add_child(batch)
		_add_far(prop, by_prop[prop], far_ab, role, network.config.block_spacing)


## Fern-Stufe (B16): grobes `_fern`-Mesh ab [far_ab]; Kleinkram endet bei 30 m.
func _add_far(
	prop: String, transforms: Array[Transform3D], far_ab: float, role: int, spacing: float
) -> void:
	if far_ab <= 0.0 or (role == QuarterBatchNode.ROLE_NEAR and not NEAR_HAS_FAR):
		return
	var far_mesh := PlantAssets.mesh_far(prop)
	if far_mesh.get_surface_count() == 0:
		return
	var end_override := NEAR_END if role == QuarterBatchNode.ROLE_NEAR else 0.0
	var far := PropInstancer.far_transforms(
		"PlantFar_%s" % prop, far_mesh, transforms, spacing, far_ab, role, end_override
	)
	far.disable_shadows()
	add_child(far)


## Mesh je Typ: Platten nur als Boden (A2.4), der Rest wind-bewusst voll.
static func _mesh_for(prop: String) -> ArrayMesh:
	if PlantAssets.is_plate(prop):
		return PlantAssets.mesh_ground(prop)
	return PlantAssets.mesh(prop)


## Sichtstufe je Pflanzentyp: Büschel, Büsche, Beete, Platten nur nah
## (A2.4-Perf), Hecken bis Mittel.
static func _near_role(prop: String) -> int:
	if prop.begins_with("hecke_"):
		return QuarterBatchNode.ROLE_MID
	return QuarterBatchNode.ROLE_NEAR
