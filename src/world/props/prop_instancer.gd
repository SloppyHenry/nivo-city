class_name PropInstancer
extends RefCounted
## Builds the MultiMesh instances of the props: one file, many renderers.
##
## All prop renderers use these helpers, so no renderer code gets
## copied around. Colors come from [NeonPalette], never from a literal.

## Glow shader for blinking and glowing instances.
const GLOW_SHADER: Shader = preload("res://assets/shaders/instanced_glow.gdshader")
## Empty color list for parts without instance colors.
const EMPTY_COLORS: Array[Color] = []
## Empty data list for parts without instance data.
const EMPTY_CUSTOMS: Array[Color] = []
## Halving of a dimension.
const HALF: float = 0.5
## Roughness of matte materials.
const DEFAULT_ROUGHNESS: float = 1.0


## One instance per box: scaled unit cubes in world coordinates.
static func boxes(
	node_name: String,
	boxes: Array[AABB],
	colors: Array[Color],
	material: Material,
	customs: Array[Color] = EMPTY_CUSTOMS
) -> MultiMeshInstance3D:
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	return mesh_instances(
		node_name, box, _centers(boxes), colors, material, customs, _scales(boxes)
	)


## One instance per point on a finished mesh.
static func points(
	node_name: String,
	mesh: Mesh,
	points: Array[Vector3],
	colors: Array[Color],
	material: Material,
	customs: Array[Color] = EMPTY_CUSTOMS
) -> MultiMeshInstance3D:
	return mesh_instances(node_name, mesh, points, colors, material, customs)


## One instance per point; [scales] same index as [points] or empty.
static func mesh_instances(
	node_name: String,
	mesh: Mesh,
	points: Array[Vector3],
	colors: Array[Color],
	material: Material,
	customs: Array[Color] = EMPTY_CUSTOMS,
	scales: Array[Vector3] = []
) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.use_custom_data = not customs.is_empty()
	mm.mesh = mesh
	mm.instance_count = points.size()
	for i: int in points.size():
		mm.set_instance_transform(i, _transform(i, points, scales))
		if mm.use_colors:
			mm.set_instance_color(i, colors[i])
		if mm.use_custom_data:
			mm.set_instance_custom_data(i, customs[i])
	var inst := MultiMeshInstance3D.new()
	inst.name = node_name
	inst.multimesh = mm
	inst.material_override = material
	return inst


## Transform of an instance: identity without scale, otherwise the scale.
static func _transform(i: int, points: Array[Vector3], scales: Array[Vector3]) -> Transform3D:
	if scales.is_empty():
		return Transform3D(Basis.IDENTITY, points[i])
	return Transform3D(Basis.from_scale(scales[i]), points[i])


## Centers of a box list.
static func _centers(boxes: Array[AABB]) -> Array[Vector3]:
	var points: Array[Vector3] = []
	for b: AABB in boxes:
		points.append(b.get_center())
	return points


## Sizes of a box list.
static func _scales(boxes: Array[AABB]) -> Array[Vector3]:
	var scales: Array[Vector3] = []
	for b: AABB in boxes:
		scales.append(b.size)
	return scales


## Quarter batch from finished transforms: one MultiMesh per quarter rectangle,
## without material override (GLB meshes keep their surface materials).
static func quarter_transforms(
	node_name: String,
	mesh: Mesh,
	transforms: Array[Transform3D],
	colors: Array[Color],
	customs: Array[Color],
	spacing: float,
	role: int
) -> QuarterBatchNode:
	return QuarterBatchNode.build(node_name, mesh, transforms, colors, customs, null, spacing, role)


## Far batch: coarse quarters with the `_fern` mesh, visible from [begin_m].
static func far_transforms(
	node_name: String,
	mesh: Mesh,
	transforms: Array[Transform3D],
	spacing: float,
	begin_m: float,
	role: int,
	end_override: float = 0.0
) -> FarBatchNode:
	return FarBatchNode.build(node_name, mesh, transforms, spacing, begin_m, role, end_override)


## One instance per finished transform (rotation and size included).
static func transforms(
	node_name: String,
	mesh: Mesh,
	transforms: Array[Transform3D],
	colors: Array[Color],
	material: Material,
	customs: Array[Color] = EMPTY_CUSTOMS
) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.use_custom_data = not customs.is_empty()
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i: int in transforms.size():
		mm.set_instance_transform(i, transforms[i])
		if mm.use_colors:
			mm.set_instance_color(i, colors[i])
		if mm.use_custom_data:
			mm.set_instance_custom_data(i, customs[i])
	var inst := MultiMeshInstance3D.new()
	inst.name = node_name
	inst.multimesh = mm
	inst.material_override = material
	return inst


## Box over a rectangle of the xz plane with bottom edge [y].
static func box_on_rect(rect: Rect2, y: float, height: float) -> AABB:
	return AABB(
		Vector3(rect.position.x, y, rect.position.y), Vector3(rect.size.x, height, rect.size.y)
	)


## Rectangle that stays north of shoreline [shore]; the southern edge is
## cut off. A flat rectangle remains if it lies fully to the south.
static func rect_north(rect: Rect2, shore: float) -> Rect2:
	if rect.position.y >= shore:
		return rect
	if rect.end.y <= shore:
		return Rect2(Vector2(rect.position.x, shore), Vector2(rect.size.x, 0.0))
	return Rect2(Vector2(rect.position.x, shore), Vector2(rect.size.x, rect.end.y - shore))


## Centered box around a point in world coordinates.
static func box_centered(center: Vector3, size: Vector3) -> AABB:
	return AABB(center - size * HALF, size)


## Glow material: with [cycle] 0 it glows steadily, otherwise it blinks.
static func glow_material(
	energy: float, cycle: float = 0.0, on_time: float = 0.0
) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = GLOW_SHADER
	mat.set_shader_parameter(&"energy", energy)
	mat.set_shader_parameter(&"cycle", cycle)
	mat.set_shader_parameter(&"on_time", on_time)
	return mat


## Collector: growing lists of boxes and colors for a shared batch.
class BoxData:
	extends RefCounted
	var boxes: Array[AABB] = []
	var colors: Array[Color] = []

	## Append a box with its color to the lists.
	func append(box: AABB, color: Color) -> void:
		boxes.append(box)
		colors.append(color)


## A batch from collected boxes with instance colors.
static func box_batch(node_name: String, data: BoxData, material: Material) -> MultiMeshInstance3D:
	return boxes(node_name, data.boxes, data.colors, material)


## Matte material with a color from the palette.
static func plain_material(
	color: Color, roughness: float = DEFAULT_ROUGHNESS
) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	return mat
