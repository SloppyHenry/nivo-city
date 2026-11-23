class_name RoadProvisional
extends Node3D
## Sofortbild einer neuen Straße: die Straße allein, aus demselben Baucode wie das Netz
## (Teilplan mit nur dieser Linie, ohne Kreuzungen), 3 cm höher. Es steht sofort nach dem
## Klick da und weicht, sobald der genaue Teil-Neubau ([RoadRebuild]) fertig ist.

const LIFT := 0.03

var _nodes: Array[MeshInstance3D] = []


## Zeigt die Linien [polys] (Array von {"line": PackedVector2Array, "cls": String}).
func show_polys(
	polys: Array, materials: Dictionary, ground: GroundHeight, ghost: Color = Color(0, 0, 0, 0)
) -> void:
	clear()
	var plan := StreetPlanData.new()
	for d: Dictionary in polys:
		var poly := StreetPlanData.Poly.new()
		poly.cls = int(StreetPlanData.CLASS_NAMES.get(d["cls"], StreetGraph.Class.GRID))
		var ys: PackedFloat32Array = d.get("ys", PackedFloat32Array())
		var line: PackedVector2Array = d["line"]
		for i: int in line.size():
			var y := ground.height_at(line[i].x, line[i].y) + (ys[i] if i < ys.size() else 0.0)
			poly.points.append(Vector3(line[i].x, y, line[i].y))
		plan.roads.append(poly)
	var surfs := RoadSurfaces.build_plan(plan, ground)
	position.y = LIFT
	for label: String in surfs:
		var mi := MeshInstance3D.new()
		mi.name = label
		mi.mesh = RoadStore.mesh_of(surfs[label])
		mi.material_override = _ghost_material(ghost) if ghost.a > 0.0 else materials.get(label)
		if ghost.a > 0.0:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_nodes.append(mi)


func clear() -> void:
	for n: MeshInstance3D in _nodes:
		n.queue_free()
	_nodes.clear()


## Durchscheinendes Material in [color] (Vorschau beim Ziehen).
static func _ghost_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.no_depth_test = false
	return mat
