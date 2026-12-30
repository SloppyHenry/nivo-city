class_name RoadProvisional
extends Node3D
## Instant preview of a new street: the street alone, from the same build code as the network
## (partial plan with only this line, without junctions), 3 cm higher. It appears right after the
## click and gives way once the exact partial rebuild ([RoadRebuild]) is done.

const LIFT := 0.03

var _nodes: Array[MeshInstance3D] = []


## Shows the lines [polys] (array of {"line": PackedVector2Array, "cls": String}).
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


## Translucent material in [color] (preview while dragging).
static func _ghost_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.no_depth_test = false
	return mat


## A change at once, without rebuilding: cuts the old surfaces of [param erased] out of
## [param store] and shows the lines [param added].
func show_change(store: RoadStore, ground: GroundHeight, added: Array, erased: Array) -> void:
	var polys: Array = []
	for d: Dictionary in erased:
		polys.append_array(RoadStore.footprint(d["line"], d["cls"]))
	if not polys.is_empty():
		store.erase_footprints(polys)
	if not added.is_empty():
		show_polys(added, store.materials, ground)
