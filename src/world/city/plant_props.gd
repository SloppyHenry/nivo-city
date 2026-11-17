class_name PlantProps
extends Node3D
## GLB-Pflanzen der Stadt (A2.3): je Typ ein MultiMesh je Viertelrechteck
## (PropInstancer.quarter_transforms) mit dem wind-bewussten Mesh aus
## [PlantAssets]. Grasbüschel nur in Sichtstufe Nah (bis 30 m), Rasenplatten
## und Hecken auch weiter.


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
		var batch := PropInstancer.quarter_transforms(
			"Plant_%s" % prop,
			_mesh_for(prop),
			by_prop[prop],
			PropInstancer.EMPTY_COLORS,
			PropInstancer.EMPTY_CUSTOMS,
			network.config.block_spacing,
			_near_role(prop)
		)
		batch.disable_shadows()
		add_child(batch)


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
