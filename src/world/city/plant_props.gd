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
		var rot := Basis.from_euler(Vector3(0.0, spec.yaw, 0.0))
		(by_prop[spec.prop] as Array[Transform3D]).append(Transform3D(rot, spec.position))
	for prop: String in by_prop:
		add_child(
			PropInstancer.quarter_transforms(
				"Plant_%s" % prop,
				PlantAssets.mesh(prop),
				by_prop[prop],
				PropInstancer.EMPTY_COLORS,
				PropInstancer.EMPTY_CUSTOMS,
				network.config.block_spacing,
				_near_role(prop)
			)
		)


## Sichtstufe je Pflanzentyp: Büschel nur nah, der Rest bis Mittel.
static func _near_role(prop: String) -> int:
	if prop.contains("grasbuechel") or prop == "ziergras" or prop == "klee":
		return QuarterBatchNode.ROLE_NEAR
	return QuarterBatchNode.ROLE_MID
