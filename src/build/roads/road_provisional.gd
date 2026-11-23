class_name RoadProvisional
extends Node3D
## Sofortbild einer neuen Straße: die Straße allein, aus demselben Baucode wie das Netz
## (Teilplan mit nur dieser Linie, ohne Kreuzungen), 3 cm höher. Es steht sofort nach dem
## Klick da und weicht, sobald der genaue Teil-Neubau ([RoadRebuild]) fertig ist.

const LIFT := 0.03

var _nodes: Array[MeshInstance3D] = []


## Zeigt die Linien [polys] (Array von {"line": PackedVector2Array, "cls": String}).
func show_polys(polys: Array, materials: Dictionary, ground: GroundHeight) -> void:
	clear()
	var plan := StreetPlanData.new()
	for d: Dictionary in polys:
		var poly := StreetPlanData.Poly.new()
		poly.cls = int(StreetPlanData.CLASS_NAMES.get(d["cls"], StreetGraph.Class.GRID))
		for v: Vector2 in d["line"]:
			poly.points.append(Vector3(v.x, ground.height_at(v.x, v.y), v.y))
		plan.roads.append(poly)
	var surfs := RoadSurfaces.build_plan(plan, ground)
	position.y = LIFT
	for label: String in surfs:
		var mi := MeshInstance3D.new()
		mi.name = label
		mi.mesh = RoadStore.mesh_of(surfs[label])
		mi.material_override = materials.get(label)
		add_child(mi)
		_nodes.append(mi)


func clear() -> void:
	for n: MeshInstance3D in _nodes:
		n.queue_free()
	_nodes.clear()
