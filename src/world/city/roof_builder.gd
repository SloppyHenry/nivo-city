class_name RoofBuilder
extends RefCounted
## baut die Satt-Dächer einer Gebäudesliste als zwei MultiMesh-Batches.
##
## Das First-Prisma wird als Einheits-Prisma instanciert und je Dach gedreht
## und skaliert. Eine Batch je First-Richtung (x und z), damit beide Richtungen
## dasselbe Mesh nutzen und die Draw Calls klein bleiben.

## Zugabe eines Sattdachs über der Grundfläche.
const ROOF_MARGIN: float = 0.35
## Maß des Einheits-Prisma für ein Sattdach.
const ROOF_MESH_SIZE := Vector3(1.0, 1.0, 1.0)
## Drehung, die den First des Prisma in x-Richtung legt (Grad).
const RIDGE_YAW_X: float = PI / 2.0
## Rauheit des Dachmaterials.
const ROOF_ROUGHNESS: float = 0.9
## Halbierung einer Maßzahl.
const HALF: float = 0.5


## Ein Knoten mit je einer Batch für First in x und First in z.
static func build(specs: Array[BuildingSpec]) -> Node3D:
	var roofs := Node3D.new()
	roofs.name = "Roofs"
	roofs.add_child(_batch(specs, true))
	roofs.add_child(_batch(specs, false))
	return roofs


## Prisma-Instanzen aller Sattdächer mit gegebenem First.
static func _batch(specs: Array[BuildingSpec], ridge_x: bool) -> MultiMeshInstance3D:
	var mesh := PrismMesh.new()
	mesh.size = ROOF_MESH_SIZE
	var placed: Array[Transform3D] = []
	for spec: BuildingSpec in specs:
		if spec.roof_form != BuildingSpec.Roof.GABLE or spec.roof_ridge_x != ridge_x:
			continue
		placed.append(_transform(spec))
	var node_name := StringName("RoofsX" if ridge_x else "RoofsZ")
	return PropInstancer.transforms(
		node_name, mesh, placed, PropInstancer.EMPTY_COLORS, _material()
	)


## Prisma über der Grundfläche: Firsthöhe, Mitte auf der Körperoberkante.
static func _transform(spec: BuildingSpec) -> Transform3D:
	var foot := spec.footprint.grow(ROOF_MARGIN)
	var center := Vector3(
		foot.get_center().x, spec.height + spec.roof_depth * HALF, foot.get_center().y
	)
	var basis := Basis.from_scale(Vector3(foot.size.x, spec.roof_depth, foot.size.y))
	if spec.roof_ridge_x:
		basis = Basis.from_euler(Vector3(0.0, RIDGE_YAW_X, 0.0))
		basis = basis.scaled(Vector3(foot.size.y, spec.roof_depth, foot.size.x))
	return Transform3D(basis, center)


## Stumpfes Material für die Dächer aus der Palette.
static func _material() -> StandardMaterial3D:
	return PropInstancer.plain_material(NeonPalette.ROOF_PROP, ROOF_ROUGHNESS)
