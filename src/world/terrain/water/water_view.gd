class_name WaterView
extends Node3D
## Visible rivers and lakes of a [HeightField]: one mesh per body with the water shader and
## the ground mist ([WaterMist]) over it. Rebuilds whenever the field's [WaterSet] changes.

var field: HeightField
## Number of bodies shown.
var body_count := 0
## Structures and falls ([WorksView]), rebuilt with the bodies.
var works_view: WorksView
## Harbour basins in the city water, rebuilt on their own.
var harbour := HarbourView.new()

var _seen: WaterSet
var _seen_version := -1
var _mat_river := WaterMaterial.new(WaterMaterial.Kind.RIVER)
var _mat_lake := WaterMaterial.new(WaterMaterial.Kind.LAKE)


func _ready() -> void:
	name = "Gewaesser"
	add_child(harbour)


## Water materials: rivers and lakes (the map editor brightens them).
func materials() -> Array[ShaderMaterial]:
	return [_mat_river, _mat_lake]


func _process(_delta: float) -> void:
	sync()


## Rebuilds if the water bodies changed (edit, undo, load).
func sync() -> void:
	if field != null and is_inside_tree():
		harbour.sync(field)
	if field == null or (field.waters == _seen and field.waters.version == _seen_version):
		return
	_seen = field.waters
	_seen_version = _seen.version
	rebuild()


func rebuild() -> void:
	for c: Node in get_children():
		if c != harbour:
			c.queue_free()
	body_count = 0
	for r: PackedFloat32Array in field.waters.rivers:
		_add(WaterMesh.river(r), _mat_river)
	for l: Dictionary in field.waters.lakes:
		_add(WaterMesh.lake(field, l), _mat_lake)
	works_view = WorksView.new()
	add_child(works_view)
	works_view.rebuild(field, _mat_lake)
	if is_inside_tree():
		var mats: Array[WaterMaterial] = [_mat_river, _mat_lake, works_view.basin_material]
		CityMirror.of(get_parent() as Node3D).serve(self, WaterMesh.places(field), mats)


func _add(arrays: Array, mat: ShaderMaterial) -> void:
	if arrays.is_empty():
		return
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.material_override = mat
	inst.layers = 1 << (CityMirror.WATER_LAYER - 1)
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)
	inst.add_child(
		WaterMist.create(WaterMesh.triangles(arrays), WaterMesh.mist_colors(arrays, field))
	)
	body_count += 1
